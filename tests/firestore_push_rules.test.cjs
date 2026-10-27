// Run against a Firestore emulator with @firebase/rules-unit-testing and firebase
// installed: NODE_PATH=<dependencies>/node_modules node --test tests/firestore_push_rules.test.cjs
const {before, after, test} = require('node:test');
const {readFileSync} = require('node:fs');
const {join} = require('node:path');
const {initializeTestEnvironment, assertSucceeds, assertFails} = require('@firebase/rules-unit-testing');
const {doc, setDoc, updateDoc, deleteDoc, serverTimestamp, arrayUnion, Timestamp} = require('firebase/firestore');
let env;
const profile = {role: 'restaurant', restaurantId: 'restaurant-1'};
const push = () => ({fcmTokens: ['test-token'], notificationsEnabled: true, fcmTokenUpdatedAt: serverTimestamp()});
const db = uid => uid ? env.authenticatedContext(uid, {email: `${uid}@example.com`}).firestore() : env.unauthenticatedContext().firestore();
before(async () => {
  env = await initializeTestEnvironment({projectId: 'demo-push-rules', firestore: {rules: readFileSync(join(__dirname, '../firestore.rules'), 'utf8')}});
  await env.withSecurityRulesDisabled(async context => {
    const store = context.firestore();
    for (const [uid, data] of Object.entries({owner: profile, other: profile, customer: {role: 'customer', restaurantId: 'restaurant-1'}, legacy: {...profile, termsAcceptedUid: 'owner'}, admin: {role: 'restaurant', restaurantId: 'restaurant-1'}})) {
      await setDoc(doc(store, 'restaurant_users', uid), data);
    }
    await setDoc(doc(store, 'admin_users', 'admin'), {role: 'admin', active: true});
  });
});
after(async () => { if (env) await env.cleanup(); });
test('owner registers, refreshes and disables push', async () => {
  const ref = doc(db('owner'), 'restaurant_users', 'owner');
  await assertSucceeds(setDoc(ref, push(), {merge: true}));
  await assertSucceeds(updateDoc(ref, {...push(), fcmTokens: arrayUnion('refreshed-token')}));
  await assertSucceeds(updateDoc(ref, {...push(), fcmTokens: [], notificationsEnabled: false}));
});
test('other users, anonymous users and legacy linkage cannot write owner tokens', async () => {
  for (const uid of ['other', null]) await assertFails(updateDoc(doc(db(uid), 'restaurant_users', 'owner'), push()));
  await assertFails(updateDoc(doc(db('owner'), 'restaurant_users', 'legacy'), push()));
});
test('cannot create or delete own restaurant membership', async () => {
  await assertFails(setDoc(doc(db('new-user'), 'restaurant_users', 'new-user'), {...profile, ...push()}));
  await assertFails(deleteDoc(doc(db('owner'), 'restaurant_users', 'owner')));
});
test('customer cannot register restaurant push', async () => {
  await assertFails(updateDoc(doc(db('customer'), 'restaurant_users', 'customer'), push()));
});
test('push cannot change membership, role or acceptance', async () => {
  for (const extra of [{role: 'admin'}, {restaurantId: 'restaurant-2'}, {termsAccepted: true}]) {
    await assertFails(updateDoc(doc(db('owner'), 'restaurant_users', 'owner'), {...push(), ...extra}));
  }
});
test('rejects invalid tokens, flags and client timestamps', async () => {
  for (const extra of [{fcmTokens: 'token'}, {fcmTokens: [123]}, {fcmTokens: ['']}, {fcmTokens: ['x'.repeat(4097)]}, {fcmTokens: Array(21).fill('token')}, {notificationsEnabled: 'true'}, {fcmTokenUpdatedAt: Timestamp.fromMillis(0)}]) {
    await assertFails(updateDoc(doc(db('owner'), 'restaurant_users', 'owner'), {...push(), ...extra}));
  }
});
test('existing terms acceptance remains allowed', async () => {
  await assertSucceeds(updateDoc(doc(db('owner'), 'restaurant_users', 'owner'), {
    termsAccepted: true, termsAcceptedAt: serverTimestamp(), termsVersion: '1.0',
    termsAcceptedBy: 'owner@example.com', termsAcceptedUid: 'owner', termsAcceptedSource: 'restaurant_panel',
  }));
});
test('active administrator retains membership management', async () => {
  await assertSucceeds(updateDoc(doc(db('admin'), 'restaurant_users', 'other'), {restaurantId: 'restaurant-2'}));
});
