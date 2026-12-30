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
const { provision, activate, renew } = require("./accounts");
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
await db.doc("owners/dev").set({ active: true });
for (const org of [c, b]) {
  await db.doc(org).set({ active: true, name: org });
  const uid = org === c ? "admin" : "foreign";
  await db
    .doc(org + "/members/" + uid)
    .set({ uid, admin: true, active: true, activation: false });
}
await db
  .doc(c + "/members/worker")
  .set({
    ...profile,
    uid: "worker",
    active: true,
    admin: false,
    activation: false,
    role: "",
    allow: [],
    deny: [],
  });
await db.doc(c + "/audit/one").set({ action: "test" });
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
  await assertSucceeds(updateDoc(doc(client, b), { active: false }));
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
  await assertSucceeds(
    setDoc(doc(client, c + "/roles/" + role), {
      name: "R",
      permissions: ["audit"],
    }),
  );
  await assertSucceeds(updateDoc(ref, { role }));
  await assertSucceeds(read());
  await assertSucceeds(updateDoc(ref, { deny: ["audit"] }));
  await assertFails(read());
  await assertSucceeds(
    updateDoc(ref, { role: "", deny: [], allow: ["audit"] }),
  );
  await assertSucceeds(read());
  await assertSucceeds(updateDoc(ref, { active: false }));
  await assertFails(read());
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
