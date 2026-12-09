// Tests for the Cloud Functions, run on the emulators: npm test
const assert = require('assert');
const { initializeApp: adminApp } = require('firebase-admin/app');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');
const { initializeApp, deleteApp } = require('firebase/app');
const { getAuth, connectAuthEmulator, createUserWithEmailAndPassword } = require('firebase/auth');
const { getFunctions, connectFunctionsEmulator, httpsCallable } = require('firebase/functions');

adminApp({ projectId: 'demo-housebusiness' });
const db = getFirestore();

const inDays = (n) => Timestamp.fromMillis(Date.now() + n * 86400000);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Waits for a trigger function to change something (they run a moment after the write).
async function waitFor(check) {
  for (let i = 0; i < 40; i++) {
    if (await check()) return;
    await sleep(250);
  }
  throw new Error('The function did not run in time');
}

// A logged in app user that can call bookViewing.
let userCount = 0;
async function signedInUser() {
  const app = initializeApp({ projectId: 'demo-housebusiness', apiKey: 'fake-key' }, `user${++userCount}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  const cred = await createUserWithEmailAndPassword(auth, `user${userCount}-${Date.now()}@test.com`, 'secret1');
  const functions = getFunctions(app, 'us-east1');
  connectFunctionsEmulator(functions, '127.0.0.1', 5001);
  return { uid: cred.user.uid, app, book: httpsCallable(functions, 'bookViewing') };
}

let seller;
let buyer;
let buyer2;

before(async () => {
  [seller, buyer, buyer2] = [await signedInUser(), await signedInUser(), await signedInUser()];
});

after(async () => {
  for (const u of [seller, buyer, buyer2]) await deleteApp(u.app);
});

beforeEach(async () => {
  await db.doc('listings/l1').set({ sellerId: seller.uid, status: 'published', title: 'Nice house' });
  await db.doc('listings/l1/slots/s1').set({ start: inDays(2), end: inDays(2.02), status: 'open' });
});

describe('bookViewing', () => {
  it('books an open time and marks it booked', async () => {
    const result = await buyer.book({ listingId: 'l1', slotId: 's1' });
    const viewing = (await db.doc(`viewings/${result.data.viewingId}`).get()).data();
    assert.equal(viewing.buyerId, buyer.uid);
    assert.equal(viewing.sellerId, seller.uid);
    assert.equal(viewing.status, 'requested');
    assert.equal((await db.doc('listings/l1/slots/s1').get()).get('status'), 'booked');
  });

  it('two buyers tapping the same time at once: only one gets it', async () => {
    const results = await Promise.allSettled([
      buyer.book({ listingId: 'l1', slotId: 's1' }),
      buyer2.book({ listingId: 'l1', slotId: 's1' }),
    ]);
    const won = results.filter((r) => r.status === 'fulfilled');
    const lost = results.filter((r) => r.status === 'rejected');
    assert.equal(won.length, 1);
    assert.equal(lost.length, 1);
    assert.match(lost[0].reason.message, /Someone just booked that time/);
  });

  it("a seller can't book their own home", async () => {
    await assert.rejects(seller.book({ listingId: 'l1', slotId: 's1' }), /your own home/);
  });

  it("can't book a home that isn't published", async () => {
    await db.doc('listings/l1').update({ status: 'sold' });
    await assert.rejects(buyer.book({ listingId: 'l1', slotId: 's1' }), /isn't for sale anymore/);
  });
});

describe('triggers', () => {
  it('a new message updates the chat preview', async () => {
    await db.doc('threads/t1').set({ participants: [buyer.uid, seller.uid], lastMessageAt: Timestamp.now() });
    await db.collection('threads/t1/messages').add({ senderId: buyer.uid, text: 'Is it still for sale?', createdAt: Timestamp.now() });
    await waitFor(async () => (await db.doc('threads/t1').get()).get('lastMessage') === 'Is it still for sale?');
  });

  it('cancelling a viewing opens the time again', async () => {
    const { data } = await buyer.book({ listingId: 'l1', slotId: 's1' });
    await db.doc(`viewings/${data.viewingId}`).update({ status: 'cancelled' });
    await waitFor(async () => (await db.doc('listings/l1/slots/s1').get()).get('status') === 'open');
  });
});
