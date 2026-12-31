// Server storage adapter only. No callable is exported from index.js.
// Authenticate upstream. The reducer must be injected by trusted server code,
// recheck permissions and time rules on EVERY retry, and have no side effects.
const { getFirestore, FieldValue } = require("firebase-admin/firestore");

function requireValid(value) {
  if (!value) throw new Error("Exchange transaction refused");
}
function identifier(value) {
  requireValid(
    typeof value === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(value),
  );
  return value;
}

async function commitExchange({ company, actor, requestId }, reduce) {
  const org = getFirestore().collection("companies").doc(identifier(company));
  const request = org.collection("exchanges").doc(identifier(requestId));
  identifier(actor);
  requireValid(typeof reduce === "function");
  return getFirestore().runTransaction(async (tx) => {
    const [companyDoc, requestDoc] = await tx.getAll(org, request);
    const item = requestDoc.data();
    requireValid(
      companyDoc.get("active") === true &&
        item &&
        item.state === "review" &&
        item.from !== item.to,
    );
    const ids = [identifier(item.from), identifier(item.to)];
    requireValid(!ids.includes(actor));
    const rosterRefs = ids.map((uid) => org.collection("rosters").doc(uid));
    const [manager, left, right, ...plans] = await tx.getAll(
      ...[actor, ...ids].map((uid) => org.collection("members").doc(uid)),
      ...rosterRefs,
    );
    for (const member of [manager, left, right])
      requireValid(
        member.get("active") === true && member.get("activation") === false,
      );
    const role = async (member) => {
      const ref = member.get("role");
      if (!ref) return null;
      const rank = (
        await tx.get(org.collection("roles").doc(identifier(ref)))
      ).data();
      return rank && (!rank.site || rank.site === member.get("site"))
        ? rank
        : null;
    };
    const roles = await Promise.all([manager, left, right].map(role));
    function allowed(member, rank, key) {
      return (
        !member.get("deny")?.includes(key) &&
        (member.get("allow")?.includes(key) || rank?.permissions?.includes(key))
      );
    }
    requireValid(
      manager.get("admin") === true ||
        (allowed(manager, roles[0], "validate") &&
          [left, right].every((m) => m.get("site") === manager.get("site"))),
    );
    for (const [i, doc] of plans.entries()) {
      const worker = i === 0 ? left : right;
      requireValid(
        allowed(worker, roles[i + 1], "swap") &&
          allowed(worker, roles[i + 1], "roster"),
      );
      requireValid(
        doc.get("published") === true &&
          Number.isSafeInteger(doc.get("revision")) &&
          doc.get("revision") === item.revisions[i],
      );
    }
    const rules = (
      await tx.get(org.collection("exchangePolicy").doc("current"))
    ).data();
    requireValid(rules && item.expires > Date.now());
    const updates = await reduce({
      actor,
      item,
      roles,
      rules,
      workers: [left.data(), right.data()],
      plans: plans.map((doc) => doc.data()),
      now: Date.now(),
    });
    requireValid(
      Array.isArray(updates) &&
        updates.length === 2 &&
        updates.every((u) => u?.days),
    );
    const at = FieldValue.serverTimestamp();
    for (const [i, ref] of rosterRefs.entries()) {
      tx.update(ref, {
        days: updates[i].days,
        revision: item.revisions[i] + 1,
      });
      tx.create(org.collection("exchangeNotices").doc(), {
        uid: ids[i],
        at,
        requestId,
        state: "approved",
      });
    }
    tx.update(request, { state: "approved", actor, at });
    tx.create(org.collection("exchangeAudit").doc(requestId), {
      actor,
      at,
      requestId,
      before: plans.map((p) => p.get("days")),
      after: updates.map((u) => u.days),
    });
  });
}
module.exports = { commitExchange };
