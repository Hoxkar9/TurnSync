// Local, operator-only entry point. Never exported as a callable.
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");

async function bootstrap(uid, email) {
  if (
    process.env.FIREBASE_AUTH_EMULATOR_HOST !== "127.0.0.1:9099" ||
    process.env.FIRESTORE_EMULATOR_HOST !== "127.0.0.1:8080"
  )
    throw Error("Emulators required");
  const user = await getAuth().getUser(uid);
  if (!user.emailVerified || user.disabled || !email || user.email !== email)
    throw Error("Verify identity first");
  const db = getFirestore();
  await db.runTransaction(async (tx) => {
    const owners = db.collection("owners");
    if (
      !(await tx.get(owners.limit(1))).empty ||
      (await tx.get(db.doc("pending/" + uid))).exists
    )
      throw Error("Bootstrap unavailable");
    tx.create(db.doc("system/bootstrap"), {
      actor: uid,
      action: "owner.init",
      at: FieldValue.serverTimestamp(),
    });
    tx.create(owners.doc(uid), { active: true });
  });
}
module.exports = { bootstrap };
if (require.main === module) {
  require("firebase-admin/app").initializeApp({ projectId: "demo-turnsync" });
  bootstrap(process.argv[2], process.argv[3]).catch(() => {
    console.error("Bootstrap denied");
    process.exitCode = 1;
  });
}
