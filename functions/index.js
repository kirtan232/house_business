// Cloud Functions for HouseBusiness.
// They use the Admin SDK, so they can write things the security rules don't let the app write.
const { setGlobalOptions } = require('firebase-functions/v2');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onDocumentCreated, onDocumentUpdated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');

initializeApp();
const db = getFirestore();

// Same region as the Firestore database.
setGlobalOptions({ region: 'us-east1', maxInstances: 5 });

// Buyer books one of the seller's open times.
// It runs in a transaction, so if two buyers tap the same time at once only one gets it.
exports.bookViewing = onCall(async (request) => {
  const buyerId = request.auth?.uid;
  if (!buyerId) throw new HttpsError('unauthenticated', 'Please log in first.');

  const { listingId, slotId } = request.data || {};
  if (typeof listingId !== 'string' || typeof slotId !== 'string') {
    throw new HttpsError('invalid-argument', 'Pick a time to book.');
  }

  const listingRef = db.doc(`listings/${listingId}`);
  const slotRef = listingRef.collection('slots').doc(slotId);
  const viewingRef = db.collection('viewings').doc();

  await db.runTransaction(async (tx) => {
    const [listingSnap, slotSnap] = await Promise.all([tx.get(listingRef), tx.get(slotRef)]);
    const listing = listingSnap.data();
    const slot = slotSnap.data();

    if (!listing || listing.status !== 'published') {
      throw new HttpsError('failed-precondition', "This home isn't for sale anymore.");
    }
    if (listing.sellerId === buyerId) {
      throw new HttpsError('failed-precondition', "You can't book a viewing of your own home.");
    }
    if (!slot || slot.status !== 'open') {
      throw new HttpsError('already-exists', 'Someone just booked that time. Please pick another one.');
    }
    if (slot.start.toMillis() < Date.now()) {
      throw new HttpsError('failed-precondition', 'That time has already passed.');
    }

    tx.update(slotRef, { status: 'booked' });
    tx.set(viewingRef, {
      listingId,
      listingTitle: listing.title,
      slotId,
      buyerId,
      sellerId: listing.sellerId,
      start: slot.start,
      end: slot.end,
      status: 'requested',
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  return { viewingId: viewingRef.id };
});

// New chat message: update the preview and time on the thread so the inbox shows it on top.
exports.onMessageCreated = onDocumentCreated('threads/{threadId}/messages/{messageId}', async (event) => {
  const message = event.data?.data();
  if (!message) return;
  const text = message.text.length > 100 ? `${message.text.slice(0, 100)}...` : message.text;
  await db.doc(`threads/${event.params.threadId}`).update({
    lastMessage: text,
    lastMessageAt: message.createdAt || Timestamp.now(),
    lastSenderId: message.senderId,
  });
});

// A viewing was cancelled or declined: open the time slot again so someone else can book it.
exports.onViewingUpdated = onDocumentUpdated('viewings/{viewingId}', async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  const freed = ['cancelled', 'declined'];
  if (before.status === after.status || !freed.includes(after.status)) return;

  const slotRef = db.doc(`listings/${after.listingId}/slots/${after.slotId}`);
  const slot = await slotRef.get();
  // Only if the time is still in the future. Old times stay booked.
  if (slot.exists && slot.data().start.toMillis() > Date.now()) {
    await slotRef.update({ status: 'open' });
  }
});
