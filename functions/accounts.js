const { randomBytes, createHash } = require("node:crypto");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { HttpsError } = require("firebase-functions/v2/https");

function temporaryPassword() {
  return "TS!" + randomBytes(18).toString("base64url");
}
function challenge(password) {
  return {
    digest: createHash("sha256").update(password).digest("hex"),
    expires: Date.now() + 86400000,
  };
}
function check(condition, code = "permission-denied") {
  if (!condition) throw new HttpsError(code, "Request denied");
}
function text(value) {
  check(
    typeof value === "string" && value.trim().length > 0 && value.length <= 100,
    "invalid-argument",
  );
  return value.trim();
}
function company(data) {
  check(/^[A-Za-z0-9]{20}$/.test(data.company), "invalid-argument");
  return getFirestore().collection("companies").doc(data.company);
}
function audit(tx, org, actor, action, target, site = "") {
  tx.create(org.collection("audit").doc(), {
    actor,
    action,
    target,
    site,
    at: FieldValue.serverTimestamp(),
  });
}
async function authorize(tx, org, actor, admin) {
  const orgDoc = await tx.get(org);
  check(orgDoc.get("active") === true);
  if (admin) {
    check(
      (await tx.get(getFirestore().doc("owners/" + actor))).get("active") ===
        true,
    );
  } else {
    const m = await tx.get(org.collection("members").doc(actor));
    check(m.get("active") === true && m.get("admin") === true);
  }
  return orgDoc.get("name");
}
async function provision(actor, data) {
  const auth = getAuth(),
    db = getFirestore(),
    org = company(data);
  const admin = data.admin === true;
  const email = text(data.email).toLowerCase();
  const profile = {
    email,
    admin,
    name: text(data.name),
    site: text(data.site),
    category: text(data.category),
    number: text(data.number),
    role: "",
    active: false,
    allow: [],
    deny: [],
  };
  await db.runTransaction((tx) => authorize(tx, org, actor, admin));
  const password = temporaryPassword();
  let user,
    created = false;
  try {
    user = await auth.createUser({
      email,
      password: randomBytes(36).toString("base64url"),
    });
    created = true;
  } catch (e) {
    if (e.code !== "auth/email-already-exists") throw e;
    user = await auth.getUserByEmail(email);
    check(
      user.emailVerified && !user.disabled && user.uid !== actor,
      "failed-precondition",
    );
  }
  const uid = user.uid;
  const link = db.doc("users/" + uid + "/access/" + org.id);
  const pending = db.doc("pending/" + uid);
  try {
    await db.runTransaction(async (tx) => {
      const name = await authorize(tx, org, actor, admin);
      check(!(await tx.get(pending)).exists, "failed-precondition");
      const member = org.collection("members").doc(uid);
      check(!(await tx.get(member)).exists, "already-exists");
      if (created) {
        tx.create(pending, { company: org.id, email });
        tx.create(db.doc("challenges/" + uid), challenge(password));
      } else {
        tx.create(org.collection("directory").doc(uid), {
          name: profile.name,
          site: profile.site,
        });
      }
      tx.create(member, {
        ...profile,
        uid,
        activation: created,
        active: !created,
      });
      if (!created) tx.create(link, { name });
      audit(
        tx,
        org,
        actor,
        admin ? "admin.create" : "worker.create",
        uid,
        profile.site,
      );
    });
  } catch (e) {
    if (created && !(await pending.get()).exists) await auth.deleteUser(uid);
    throw e;
  }
  return { uid, temporary: created ? password : null };
}

// The administrator only knows a one-use invitation. The actual Auth password
// is established independently via the mailbox using Firebase password reset.
async function renew(actor, data) {
  const org = company(data),
    db = getFirestore(),
    uid = text(data.uid);
  check(!uid.includes("/") && uid !== actor);
  const temporary = temporaryPassword();
  await db.runTransaction(async (tx) => {
    const member = await tx.get(org.collection("members").doc(uid));
    check(member.get("activation") === true);
    await authorize(tx, org, actor, member.get("admin"));
    check((await tx.get(db.doc("pending/" + uid))).get("company") === org.id);
    tx.set(db.doc("challenges/" + uid), challenge(temporary));
    audit(tx, org, actor, "invite.renew", uid, member.get("site"));
  });
  return { temporary };
}

async function activate(actor, data) {
  const db = getFirestore(),
    pending = db.doc("pending/" + actor),
    secret = db.doc("challenges/" + actor);
  const digest = challenge(text(data.temporary)).digest;
  const account = await getAuth().getUser(actor);
  await db.runTransaction(async (tx) => {
    const state = (await tx.get(pending)).data();
    const proof = (await tx.get(secret)).data();
    check(
      state &&
        account.emailVerified &&
        account.email === state.email &&
        !account.disabled,
    );
    check(
      proof && proof.expires > Date.now() && proof.digest === digest,
      "failed-precondition",
    );
    const org = company(state),
      member = org.collection("members").doc(actor);
    const m = await tx.get(member);
    const companyDoc = await tx.get(org);
    check(m.get("activation") === true && companyDoc.get("active") === true);
    tx.create(db.doc("users/" + actor + "/access/" + org.id), {
      name: companyDoc.get("name"),
    });
    tx.update(member, { activation: false, active: true });
    tx.create(org.collection("directory").doc(actor), {
      name: m.get("name"),
      site: m.get("site"),
    });
    tx.set(db.doc("sessions/" + actor), {
      after: Math.floor(Date.now() / 1000),
    });
    tx.delete(secret);
    tx.delete(pending);
    audit(tx, org, actor, "activated", actor, m.get("site"));
  });
  return { ok: true };
}

function rights(values) {
  check(
    Array.isArray(values) &&
      values.length <= 6 &&
      values.every((v) =>
        ["audit", "team", "roster", "import", "swap", "validate"].includes(v),
      ),
    "invalid-argument",
  );
  return [...new Set(values)];
}

// Every administrative write and its audit event commit together.
async function manage(actor, data) {
  const db = getFirestore();
  const org =
    data.action === "create" ? db.collection("companies").doc() : company(data);
  const { action, active } = data;
  await db.runTransaction(async (tx) => {
    let target = org.id,
      site = "";
    if (action === "create" || action === "company") {
      check((await tx.get(db.doc("owners/" + actor))).get("active") === true);
      if (action === "create")
        tx.create(org, { name: text(data.name), active: true });
      else {
        check(typeof active === "boolean", "invalid-argument");
        tx.update(org, { active });
      }
    } else if (action === "role") {
      await authorize(tx, org, actor, false);
      check(
        typeof data.id === "string" && /^[a-zA-Z0-9]{20}$/.test(data.id),
        "invalid-argument",
      );
      target = data.id;
      site = data.site === "" ? "" : text(data.site);
      tx.set(org.collection("roles").doc(target), {
        name: text(data.name),
        permissions: rights(data.permissions),
        site,
      });
    } else {
      target = text(data.uid);
      check(target !== actor && !target.includes("/"));
      const ref = org.collection("members").doc(target);
      const m = (await tx.get(ref)).data();
      check(m && typeof m.admin === "boolean");
      site = m.site;
      const orgName = await authorize(tx, org, actor, m.admin);
      if (action === "cancel") {
        const pending = db.doc("pending/" + target);
        check(
          m.activation && (await tx.get(pending)).get("company") === org.id,
        );
        tx.delete(db.doc("challenges/" + target));
      } else if (action === "status") {
        check(!m.activation && typeof active === "boolean");
        tx.update(ref, { active });
        const link = db.doc("users/" + target + "/access/" + org.id);
        const entry = org.collection("directory").doc(target);
        if (active) {
          tx.set(link, { name: orgName });
          tx.set(entry, { name: m.name, site });
        } else {
          tx.delete(link);
          tx.delete(entry);
        }
      } else {
        check(action === "assign" && !m.admin && !m.activation);
        const role = data.role;
        if (role !== "") {
          check(typeof role === "string" && /^[a-zA-Z0-9]{20}$/.test(role));
          const rank = (await tx.get(org.collection("roles").doc(role))).data();
          check(
            rank && (!rank.site || rank.site === m.site),
            "failed-precondition",
          );
        }
        tx.update(ref, {
          role,
          allow: rights(data.allow),
          deny: rights(data.deny),
        });
      }
    }
    audit(
      tx,
      org,
      actor,
      typeof active === "boolean" && ["company", "status"].includes(action)
        ? action + (active ? ".enable" : ".disable")
        : action,
      target,
      site,
    );
  });
  return { company: org.id };
}
module.exports = { activate, provision, renew, manage };
