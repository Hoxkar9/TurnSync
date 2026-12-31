import test, { after } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from "@firebase/rules-unit-testing";
import {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  getDocs,
  collection,
  query,
  where,
} from "firebase/firestore";
assert.equal(process.env.FIRESTORE_EMULATOR_HOST, "127.0.0.1:8080");
assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST, "127.0.0.1:9099");
const require = createRequire(
  new URL("../functions/index.js", import.meta.url),
);
const projectId = "demo-turnsync";
const app = require("firebase-admin/app").initializeApp({ projectId });
const db = require("firebase-admin/firestore").getFirestore();
const auth = require("firebase-admin/auth").getAuth();
const { provision, activate, renew, manage } = require("./accounts");
const env = await initializeTestEnvironment({ projectId });
after(async () => {
  await env.cleanup();
  await app.delete();
});
const user = (uid, verified = true, time = 100) =>
  env
    .authenticatedContext(uid, {
      email_verified: verified,
      auth_time: time,
      firebase: { sign_in_provider: "password" },
    })
    .firestore();
const company = "a".repeat(20),
  other = "b".repeat(20),
  c = "companies/" + company,
  b = "companies/" + other;
const role = "r".repeat(20);
const profile = {
  name: "Demo",
  site: "Central",
  category: "A",
  number: "1",
  email: "demo@example.org",
};
const { bootstrap } = require("./bootstrap");
const owner = await auth.createUser({
  uid: "dev",
  email: "dev@example.org",
  password: "Example-Only-2027",
});
await assert.rejects(bootstrap("dev", owner.email));
await auth.updateUser("dev", { emailVerified: true });
await assert.rejects(bootstrap("dev", "other@example.org"));
await bootstrap("dev", owner.email);
test("one-time owner, callable transport and audit", async () => {
  await assert.rejects(bootstrap("dev", owner.email));
  const url = "http://127.0.0.1:5001/demo-turnsync/europe-southwest1/manage";
  const call = (token) =>
    fetch(url, {
      signal: AbortSignal.timeout(100000),
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        ...(token ? { Authorization: "Bearer " + token } : {}),
      },
      body: JSON.stringify({ data: { action: "create", name: "Demo HTTP" } }),
    });
  assert.equal((await call()).status, 401);
  const login = await fetch(
    "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake",
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email: owner.email,
        password: "Example-Only-2027",
        returnSecureToken: true,
      }),
    },
  );
  const response = await call((await login.json()).idToken);
  assert.equal(response.status, 200);
  const { result } = await response.json();
  assert.equal(
    (
      await db.collection("companies/" + result.company + "/audit").get()
    ).docs[0].get("actor"),
    "dev",
  );
});
for (const org of [c, b]) {
  await db.doc(org).set({ active: true, name: org });
  const uid = org === c ? "admin" : "foreign";
  await db
    .doc(org + "/members/" + uid)
    .set({ uid, admin: true, active: true, activation: false });
}
await db.doc(c + "/members/worker").set({
  ...profile,
  uid: "worker",
  active: true,
  admin: false,
  activation: false,
  role: "",
  allow: [],
  deny: [],
});
await db.doc(c + "/audit/one").set({ action: "test", site: "Central" });
test("anonymous, unverified, unassigned and foreign administrators", async () => {
  for (const client of [
    env.unauthenticatedContext().firestore(),
    user("admin", false),
    user("unknown"),
    user("foreign"),
  ]) {
    await assertFails(getDoc(doc(client, c)));
    await assertFails(getDocs(collection(client, c + "/members")));
    await assertFails(
      updateDoc(doc(client, c + "/members/worker"), { active: false }),
    );
  }
});
test("owner manages companies and only sees administrators", async () => {
  const client = user("dev");
  await assertSucceeds(
    getDocs(
      query(collection(client, c + "/members"), where("admin", "==", true)),
    ),
  );
  await assertFails(getDoc(doc(client, c + "/members/worker")));
  await assertFails(updateDoc(doc(client, b), { active: false }));
  await manage("dev", { action: "company", company: other, active: false });
  await assertFails(getDoc(doc(user("foreign"), b)));
});
test("no client can promote itself or forge membership", async () => {
  for (const uid of ["worker", "admin", "unknown"]) {
    const client = user(uid);
    await assertFails(setDoc(doc(client, "owners/" + uid), { active: true }));
    await assertFails(
      setDoc(doc(client, b + "/members/" + uid), { admin: true }),
    );
    await assertFails(
      updateDoc(doc(client, c + "/members/worker"), { admin: true }),
    );
    await assertFails(
      updateDoc(doc(client, c + "/members/" + uid), { allow: ["audit"] }),
    );
  }
});
test("role limited to company, individual denial takes priority and suspension cuts access", async () => {
  const client = user("admin"),
    worker = user("worker"),
    ref = doc(client, c + "/members/worker");
  const read = () => getDoc(doc(worker, c + "/audit/one"));
  await assertFails(read());
  await assertFails(
    setDoc(doc(worker, c + "/roles/" + role), {
      name: "R",
      permissions: ["audit"],
    }),
  );
  await assertFails(
    setDoc(doc(client, c + "/roles/" + role), {
      name: "R",
      permissions: ["admin"],
    }),
  );
  const rank = {
    action: "role",
    company,
    id: role,
    name: "R",
    permissions: ["audit"],
    site: "Central",
  };
  const assign = {
    action: "assign",
    company,
    uid: "worker",
    role,
    allow: [],
    deny: [],
  };
  await assertFails(updateDoc(ref, { role }));
  await assert.rejects(manage("foreign", rank));
  await assert.rejects(manage("admin", { ...rank, permissions: ["admin"] }));
  await assert.rejects(manage("worker", assign));
  await manage("admin", rank);
  await manage("admin", assign);
  await db.doc(c + "/audit/another").set({ site: "Other", action: "test" });
  await assertFails(getDoc(doc(worker, c + "/audit/another")));
  await assertFails(getDocs(collection(worker, c + "/audit")));
  await assertSucceeds(
    getDocs(
      query(collection(worker, c + "/audit"), where("site", "==", "Central")),
    ),
  );
  await assertSucceeds(read());
  await assertSucceeds(getDoc(doc(worker, c + "/roles/" + role)));
  await manage("admin", { ...rank, site: "Other" });
  await assertFails(getDoc(doc(worker, c + "/roles/" + role)));
  await assertFails(read());
  await assert.rejects(manage("admin", assign));
  await manage("admin", rank);
  await manage("admin", { ...assign, deny: ["audit"] });
  await assertFails(read());
  await manage("admin", { ...assign, role: "", allow: ["audit"] });
  await assertSucceeds(read());
  await manage("admin", {
    action: "status",
    company,
    uid: "worker",
    active: false,
  });
  await assertFails(read());
  await assertFails(setDoc(doc(client, c + "/audit/one"), { actor: "fake" }));
  assert.equal(
    (
      await db
        .collection(c + "/audit")
        .where("action", "==", "status.disable")
        .get()
    ).size,
    1,
  );
});
test("revoked and expired provisional credentials cannot be consumed", async () => {
  const data = { ...profile, company, email: "expired@example.org" };
  const invite = await provision("admin", data);
  const uid = invite.uid;
  await auth.updateUser(uid, { emailVerified: true });
  await db.doc("challenges/" + uid).update({ expires: 0 });
  await assert.rejects(activate(uid, invite));
  const replacement = await renew("admin", { company, uid });
  await assert.rejects(manage("foreign", { company, action: "cancel", uid }));
  await manage("admin", { company, action: "cancel", uid });
  await assert.rejects(activate(uid, replacement));
  await assertFails(getDoc(doc(user(uid), c)));
});
test("provisional access, mandatory rotation and stale tokens", async () => {
  const data = { ...profile, company };
  for (const actor of ["foreign", "worker", "dev"])
    await assert.rejects(provision(actor, data));
  await assert.rejects(provision("admin", { ...data, admin: true }));
  const { uid, temporary } = await provision("admin", data);
  const login = async (password) =>
    (
      await fetch(
        "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake",
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            email: data.email,
            password,
            returnSecureToken: true,
          }),
        },
      )
    ).ok;
  assert.equal(await login(temporary), false);
  const password = "Demo-only-new-123";
  await assert.rejects(activate(uid, { temporary }));
  const base = "http://127.0.0.1:9099";
  const post = async (action, body) =>
    fetch(
      base +
        "/identitytoolkit.googleapis.com/v1/accounts:" +
        action +
        "?key=fake",
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      },
    );
  assert.ok(
    (
      await post("sendOobCode", {
        requestType: "PASSWORD_RESET",
        email: data.email,
      })
    ).ok,
  );
  const { oobCodes } = await (
    await fetch(base + "/emulator/v1/projects/" + projectId + "/oobCodes")
  ).json();
  const { oobCode } = oobCodes.find((code) => code.email === data.email);
  assert.ok(
    (await post("resetPassword", { oobCode, newPassword: password })).ok,
  );
  assert.ok(await login(password));
  if (!(await auth.getUser(uid)).emailVerified)
    await auth.updateUser(uid, { emailVerified: true });
  await assertFails(getDoc(doc(user(uid), "challenges/" + uid)));
  await assert.rejects(renew("foreign", { company, uid }));
  const next = await renew("admin", { company, uid });
  await assertFails(getDoc(doc(user(uid), c)));
  await assertFails(
    updateDoc(doc(user("admin"), c + "/members/" + uid), { active: true }),
  );
  await assert.rejects(activate(uid, { temporary }));
  await activate(uid, next);
  await assert.rejects(activate(uid, next));
  await assert.rejects(activate(uid, { temporary }));
  assert.equal(await login(temporary), false);
  assert.ok(await login(password));
  await assertFails(getDoc(doc(user(uid), c)));
  await assertSucceeds(
    getDoc(doc(user(uid, true, Math.ceil(Date.now() / 1000) + 2), c)),
  );
});
test("worker sees only personal schedule, no writes, no company crossovers", async () => {
  const client = user("worker"),
    member = db.doc(c + "/members/worker");
  await member.update({ active: true, allow: ["roster"] });
  await db.doc(c + "/rosters/worker").set({ days: { "2027-01-03": "M" } });
  await assertSucceeds(getDoc(doc(client, c + "/rosters/worker")));
  await assertFails(getDoc(doc(client, c + "/rosters/admin")));
  await assertFails(getDoc(doc(client, b + "/rosters/worker")));
  await assertFails(setDoc(doc(client, c + "/rosters/worker"), { days: {} }));
  await assertFails(getDoc(doc(client, c + "/roles/" + role)));
  await member.update({ active: false });
  await assertFails(getDoc(doc(client, c + "/members/worker")));
  await assertFails(getDoc(doc(client, c + "/rosters/worker")));
});
test("owner can appoint administrator, same identity can join another company independently", async () => {
  const { uid } = await provision("dev", {
    ...profile,
    company,
    email: "director@example.org",
    admin: true,
  });
  await assert.rejects(renew("admin", { company, uid }));
  await assert.rejects(provision("dev", { ...profile, company, admin: true }));
  await db.doc(b).update({ active: true });
  const second = await provision("foreign", { ...profile, company: other });
  assert.equal(second.temporary, null);
  assert.equal(second.uid, (await auth.getUserByEmail(profile.email)).uid);
  assert.equal(
    (await db.doc(b + "/members/" + second.uid).get()).get("admin"),
    false,
  );
});
test("revoking a membership preserves other companies and the stored schedule", async () => {
  const identity = await auth.getUserByEmail(profile.email);
  const uid = identity.uid;
  const client = user(uid, true, Math.ceil(Date.now() / 1000) + 2);
  const roster = c + "/rosters/" + uid;
  const saved = { days: { "2027-01-03": "N" } };
  await db.doc(roster).set(saved);
  await manage("admin", {
    company,
    action: "assign",
    uid,
    role: "",
    allow: ["roster"],
    deny: [],
  });
  await assertSucceeds(getDoc(doc(client, roster)));
  await assertSucceeds(getDoc(doc(client, b)));
  const revoke = { company, action: "status", uid, active: false };
  await assert.rejects(manage("foreign", revoke));
  await manage("admin", revoke);
  await assertFails(getDoc(doc(client, roster)));
  await assertFails(getDoc(doc(client, c)));
  await assertSucceeds(getDoc(doc(client, b)));
  await manage("admin", { ...revoke, active: true });
  assert.deepEqual((await getDoc(doc(client, roster))).data(), saved);
});

test("callable boundary rejects unauthenticated, stale and suspended requests", async () => {
  const api = require("./index");
  const { uid, email } = await auth.createUser({
    uid: "admin",
    email: "admin@example.org",
    emailVerified: true,
  });
  const request = {
    data: { ...profile, company, email: "new@example.org" },
    auth: {
      uid,
      token: {
        email,
        email_verified: true,
        auth_time: Math.ceil(Date.now() / 1000) + 1,
        firebase: { sign_in_provider: "password" },
      },
    },
  };
  for (const endpoint of Object.values(api)) {
    await assert.rejects(endpoint.run({ data: {} }), {
      code: "unauthenticated",
    });
  }
  const created = await api.provision.run(request);
  assert.ok(created.uid);
  await db.doc("sessions/admin").set({ after: request.auth.token.auth_time });
  await assert.rejects(api.provision.run(request), { code: "unauthenticated" });
  await db.doc("sessions/admin").delete();
  await auth.updateUser(uid, { disabled: true });
  await assert.rejects(api.provision.run(request), { code: "unauthenticated" });
});

test("exchange store rejects stale and concurrent updates; both rosters and audit commit together", async () => {
  const { commitExchange } = require("./exchange-store");
  const tenant = "exchangeDemo",
    base = "companies/" + tenant;
  const store = db.doc(base);
  await store.set({ name: "Trial", active: true });
  await db.doc(base + "/exchangePolicy/current").set({ rest: 12 });
  for (const uid of ["lead", "one", "two"]) {
    await db
      .doc(base + "/members/" + uid)
      .set({
        active: true,
        activation: false,
        site: "Central",
        admin: uid === "lead",
        allow: ["swap", "roster"],
        deny: [],
      });
    await db
      .doc(base + "/rosters/" + uid)
      .set({
        published: true,
        revision: 1,
        days: { "2028-05-01": uid === "one" ? "M" : "T" },
      });
  }
  const original = {
    state: "review",
    from: "one",
    to: "two",
    revisions: [1, 1],
    expires: Date.now() + 60000,
  };
  const requestId = "pending";
  const request = db.doc(base + "/exchanges/" + requestId);
  await request.set(original);
  const args = { actor: "lead", company: tenant, requestId };
  const reduce = ({ plans }) => [plans[1], plans[0]];
  await assertFails(
    updateDoc(doc(user("lead"), request.path), { state: "approved" }),
  );
  await assertFails(getDoc(doc(user("one"), request.path)));
  await assert.rejects(commitExchange({ ...args, actor: "foreign" }, reduce));
  await assert.rejects(commitExchange({ ...args, actor: "one" }, reduce));
  await assert.rejects(
    commitExchange(args, () => {
      throw Error("invalid rest");
    }),
  );
  assert.equal((await db.doc(base + "/rosters/one").get()).get("revision"), 1);
  await db.doc(base + "/exchanges/stale").set(original);
  const attempts = await Promise.allSettled([
    commitExchange(args, reduce),
    commitExchange(args, reduce),
  ]);
  assert.equal(attempts.filter((x) => x.status === "fulfilled").length, 1);
  await assert.rejects(commitExchange({ ...args, requestId: "stale" }, reduce));
  assert.equal(
    (await db.doc(base + "/rosters/one").get()).get("days")["2028-05-01"],
    "T",
  );
  assert.equal(
    (await db.doc(base + "/rosters/two").get()).get("days")["2028-05-01"],
    "M",
  );
  assert.equal((await store.collection("exchangeAudit").get()).size, 1);
  assert.equal((await store.collection("exchangeNotices").get()).size, 2);
});
