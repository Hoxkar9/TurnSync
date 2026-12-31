const { initializeApp, getApps } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { activate, provision, renew } = require("./accounts");
if (!getApps().length) initializeApp();
function endpoint(handler) {
  return onCall(
    { region: "europe-southwest1", maxInstances: 3 },
    async (request) => {
      const a = request.auth;
      if (
        !a?.token.email_verified ||
        !Number.isInteger(a.token.auth_time) ||
        a.token.firebase.sign_in_provider !== "password"
      ) {
        throw new HttpsError("unauthenticated", "Verified session required");
      }
      const user = await getAuth().getUser(a.uid);
      const session = await getFirestore()
        .doc("sessions/" + a.uid)
        .get();
      if (
        user.disabled ||
        !user.emailVerified ||
        user.email !== a.token.email ||
        a.token.auth_time <= (session.get("after") ?? 0) ||
        a.token.auth_time * 1000 < Date.parse(user.tokensValidAfterTime)
      ) {
        throw new HttpsError("unauthenticated", "Sign in again");
      }
      try {
        return await handler(a.uid, request.data);
      } catch (e) {
        if (e instanceof HttpsError) throw e;
        throw new HttpsError(
          "failed-precondition",
          "Unable to complete operation",
        );
      }
    },
  );
}
exports.provision = endpoint(provision);
exports.activate = endpoint(activate);
exports.renew = endpoint(renew);
exports.manage = endpoint(require("./accounts").manage);
