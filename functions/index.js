// LiveFitness server: friends, nudges, server time, backup restore,
// account deletion. Location never arrives here.
const { setGlobalOptions } = require('firebase-functions/v2');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onDocumentUpdated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

admin.initializeApp();
setGlobalOptions({ region: 'europe-west1', maxInstances: 10 });

const db = getFirestore();
const NUDGE_LOCK_DAYS = 3;

function uidOf(req) {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Serve un account.');
  return req.auth.uid;
}

const friendsOf = (uid) => db.collection('private').doc(uid).collection('friends');

async function nameOf(uid) {
  const p = await db.collection('profiles').doc(uid).get();
  const n = p.exists ? (p.get('name') || '').trim() : '';
  return n || 'Un amico';
}

async function push(uid, title, body) {
  const priv = await db.collection('private').doc(uid).get();
  const token = priv.exists ? priv.get('token') : null;
  if (!token) return false;
  try {
    await admin.messaging().send({
      token,
      notification: { title, body },
      android: { notification: { channelId: 'amici' } },
      apns: { payload: { aps: { sound: 'default' } } },
    });
    return true;
  } catch (e) {
    // a dead token: forget it
    if (String(e.code || '').includes('registration-token-not-registered')) {
      await priv.ref.update({ token: FieldValue.delete() });
    }
    return false;
  }
}

/** Days between two local day keys (yyyy-mm-dd). */
function daysBetween(a, b) {
  return Math.round((Date.parse(b + 'T00:00:00Z') - Date.parse(a + 'T00:00:00Z')) / 86400000);
}

/** Days without training of a profile, as of the day key [today]. */
function idleOn(p, today) {
  if (!p || !p.day) return 0;
  const elapsed = Math.max(0, daysBetween(p.day, today));
  return p.doneToday ? Math.max(0, elapsed - 1) : (p.idle || 0) + elapsed;
}

// ---------------------------------------------------------------------------

/** Server time: the app closes the day by this clock. */
exports.now = onCall(() => ({ ms: Date.now() }));

/** Adds a friend by invite code, on both sides. */
exports.addFriend = onCall(async (req) => {
  const me = uidOf(req);
  const code = String((req.data && req.data.code) || '').toUpperCase();
  if (!/^[A-Z0-9]{6}$/.test(code)) throw new HttpsError('invalid-argument', 'Codice non valido.');
  const c = await db.collection('codes').doc(code).get();
  if (!c.exists) throw new HttpsError('not-found', 'Nessuno con questo codice.');
  const other = c.get('uid');
  if (other === me) throw new HttpsError('invalid-argument', 'È il tuo codice.');

  const [mine, theirs, already] = await Promise.all([
    db.collection('private').doc(me).get(),
    db.collection('private').doc(other).get(),
    friendsOf(me).doc(other).get(),
  ]);
  if (already.exists) throw new HttpsError('already-exists', 'Già amici.');
  const blocked = (d) => (d.exists && d.get('blocked')) || [];
  if (blocked(theirs).includes(me) || blocked(mine).includes(other)) {
    throw new HttpsError('permission-denied', 'Non si può aggiungere.');
  }
  const since = FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.set(friendsOf(me).doc(other), { since });
  batch.set(friendsOf(other).doc(me), { since });
  await batch.commit();
  await push(other, 'LiveFitness', `${await nameOf(me)} ti ha aggiunto agli amici. La sua isola è nella lista.`);
  return { uid: other };
});

/** "Chiedi a X di tornare": one push, then 3 days of lock. */
exports.nudge = onCall(async (req) => {
  const me = uidOf(req);
  const other = String((req.data && req.data.friend) || '');
  const link = friendsOf(me).doc(other);
  const l = await link.get();
  if (!other || !l.exists) throw new HttpsError('not-found', 'Non siete amici.');
  const last = l.get('nudgedAt');
  if (last && Date.now() - last.toMillis() < NUDGE_LOCK_DAYS * 86400000 - 3600000) {
    throw new HttpsError('resource-exhausted', 'Di nuovo tra qualche giorno.');
  }
  await link.update({ nudgedAt: FieldValue.serverTimestamp() });
  const sent = await push(other, 'LiveFitness',
    `${await nameOf(me)} ti aspetta sull’isola. Una giornata attiva e torna tutto.`);
  return { sent };
});

/** Removes a friend from both lists; with block, they cannot add you again. */
exports.removeFriend = onCall(async (req) => {
  const me = uidOf(req);
  const other = String((req.data && req.data.friend) || '');
  if (!other) throw new HttpsError('invalid-argument', 'Manca l’amico.');
  const batch = db.batch();
  batch.delete(friendsOf(me).doc(other));
  batch.delete(friendsOf(other).doc(me));
  if (req.data.block === true) {
    batch.set(db.collection('private').doc(me), { blocked: FieldValue.arrayUnion(other) }, { merge: true });
  }
  await batch.commit();
  return {};
});

/** A friend who was stopped for 2 days or more is back: tell their friends. */
exports.friendBack = onDocumentUpdated('profiles/{uid}', async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (!after || !after.doneToday || !after.day) return;
  if (before && before.doneToday && before.day === after.day) return; // already counted today
  const idleBefore = idleOn(before, after.day);
  if (idleBefore < 2) return;
  const uid = event.params.uid;
  const name = (after.name || '').trim() || 'Un amico';
  const friends = await friendsOf(uid).get();
  await Promise.all(friends.docs.map((d) =>
    push(d.id, 'LiveFitness', `${name} ha ripreso: giornata fatta dopo ${idleBefore} giorni di pausa.`)));
});

/**
 * Restores a backup from its recovery code onto the caller's new account:
 * island, invite code, friends. The old account is deleted.
 */
exports.claimBackup = onCall(async (req) => {
  const me = uidOf(req);
  const hash = String((req.data && req.data.hash) || '');
  if (!/^[0-9a-f]{64}$/.test(hash)) throw new HttpsError('invalid-argument', 'Codice non valido.');
  const found = await db.collection('private').where('recovery', '==', hash).limit(1).get();
  if (found.empty) throw new HttpsError('not-found', 'Nessun backup.');
  const oldDoc = found.docs[0];
  const old = oldDoc.id;
  if (old === me) return { state: oldDoc.get('state') || null };

  const [profile, links, codes, shares] = await Promise.all([
    db.collection('profiles').doc(old).get(),
    friendsOf(old).get(),
    db.collection('codes').where('uid', '==', old).get(),
    db.collection('shares').where('uid', '==', old).get(),
  ]);
  const batch = db.batch();
  const data = oldDoc.data();
  delete data.token;
  batch.set(db.collection('private').doc(me), data, { merge: true }); // keeps this phone's push token
  if (profile.exists) batch.set(db.collection('profiles').doc(me), profile.data());
  for (const l of links.docs) {
    batch.set(friendsOf(me).doc(l.id), l.data());
    batch.delete(friendsOf(l.id).doc(old));
    batch.set(friendsOf(l.id).doc(me), l.data());
    batch.delete(l.ref);
  }
  for (const c of codes.docs) batch.set(c.ref, { uid: me });
  for (const s of shares.docs) batch.update(s.ref, { uid: me });
  batch.delete(oldDoc.ref);
  batch.delete(db.collection('profiles').doc(old));
  await batch.commit();
  await admin.auth().deleteUser(old).catch(() => {});
  return { state: data.state || null };
});

/** Deletes the account and everything about it on the server. */
exports.deleteAccount = onCall(async (req) => {
  const me = uidOf(req);
  const [links, codes, shares] = await Promise.all([
    friendsOf(me).get(),
    db.collection('codes').where('uid', '==', me).get(),
    db.collection('shares').where('uid', '==', me).get(),
  ]);
  const batch = db.batch();
  for (const l of links.docs) {
    batch.delete(friendsOf(l.id).doc(me));
    batch.delete(l.ref);
  }
  for (const d of [...codes.docs, ...shares.docs]) batch.delete(d.ref);
  batch.delete(db.collection('profiles').doc(me));
  batch.delete(db.collection('private').doc(me));
  await batch.commit();
  await admin.auth().deleteUser(me);
  return {};
});
