const {randomBytes} = require('node:crypto');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');

function check(condition, code='permission-denied') {
  if (!condition) throw new HttpsError(code, 'Request denied');
}
function text(value) {
  check(typeof value==='string' && value.trim().length>0 && value.length<=100,'invalid-argument');
  return value.trim();
}
function company(data) {
  check(/^[A-Za-z0-9]{20}$/.test(data.company),'invalid-argument');
  return getFirestore().collection('companies').doc(data.company);
}
function audit(tx, org, actor, action, target) {
  tx.create(org.collection('audit').doc(),{actor,action,target,at:FieldValue.serverTimestamp()});
}
async function authorize(tx,org,actor,admin) {
  const orgDoc=await tx.get(org);
  check(orgDoc.get('active')===true);
  if (admin) {
    check((await tx.get(getFirestore().doc('owners/'+actor))).get('active')===true);
  } else {
    const m=await tx.get(org.collection('members').doc(actor));
    check(m.get('active')===true && m.get('admin')===true);
  }
  return orgDoc.get('name');
}
async function provision(actor,data) {
  const auth=getAuth(), db=getFirestore(), org=company(data);
  const admin=data.admin===true;
  const email=text(data.email).toLowerCase();
  const profile={email,admin,name:text(data.name),site:text(data.site),
    category:text(data.category),number:text(data.number),role:'',active:false,allow:[],deny:[]};
  await db.runTransaction(tx=>authorize(tx,org,actor,admin));
  const password='TS!'+randomBytes(18).toString('base64url');
  let user,created=false;
  try {
    user=await auth.createUser({email,password});
    created=true;
  } catch(e) {
    if(e.code!=='auth/email-already-exists') throw e;
    user=await auth.getUserByEmail(email);
    check(user.emailVerified && !user.disabled && user.uid!==actor,'failed-precondition');
  }
  const uid=user.uid;
  const link=db.doc('users/'+uid+'/access/'+org.id);
  const pending=db.doc('pending/'+uid);
  try {
    await db.runTransaction(async tx=>{
      const name=await authorize(tx,org,actor,admin);
      check(!(await tx.get(pending)).exists,'failed-precondition');
      const member=org.collection('members').doc(uid);
      check(!(await tx.get(member)).exists,'already-exists');
      if(created) tx.create(pending,{company:org.id,email,expires:Date.now()+86400000});
      tx.create(member,{...profile,uid,activation:created,active:!created});
      tx.create(link,{name});
      audit(tx,org,actor,admin?'admin.create':'worker.create',uid);
    });
  } catch(e) {
    if(created && !(await link.get()).exists) await auth.deleteUser(uid);
    throw e;
  }
  return {uid,temporary:created?password:null};
}

async function activate(actor,data) {
  const db=getFirestore(),auth=getAuth(),pending=db.doc('pending/'+actor);
  const password=data.password;
  check(typeof password==='string' && password.length>=12 && password.length<=128 &&
    !password.startsWith('TS!'),'invalid-argument');
  const account=await auth.getUser(actor);
  const state=(await pending.get()).data();
  check(state && account.emailVerified && account.email===state.email && !account.disabled);
  const org=company(state);
  // Claim the attempt before changing Auth. A partial failure keeps all access closed.
  await db.runTransaction(async tx=>{
    const current=(await tx.get(pending)).data();
    const m=await tx.get(org.collection('members').doc(actor));
    check(current && !current.locked && current.expires>Date.now() && m.get('activation')===true &&
      (await tx.get(org)).get('active')===true);
    tx.update(pending,{locked:true});
  });
  await auth.updateUser(actor,{password});
  await auth.revokeRefreshTokens(actor);
  await db.runTransaction(async tx=>{
    const member=org.collection('members').doc(actor);
    check((await tx.get(member)).get('activation')===true);
    tx.update(member,{activation:false,active:true});
    tx.set(db.doc('sessions/'+actor),{after:Math.floor(Date.now()/1000)});
    tx.delete(pending);
    audit(tx,org,actor,'activated',actor);
  });
  return {ok:true};
}
module.exports={activate,provision};
