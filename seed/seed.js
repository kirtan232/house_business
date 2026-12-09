// Puts 60 sample homes, 4 sellers, and 1 buyer into Firebase.
//
//   npm run seed -- --yes        real project (needs service-account.json and SEED_PASSWORD)
//   npm run seed:emulator        local emulator, for trying it out safely
//   npm run seed -- --reset --yes   removes the sample homes and their photos
//
// Every run removes the old sample homes first, so running it twice doesn't make 120.
// It uses the Admin SDK, which skips the security rules, so it can make seller accounts.
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { initializeApp, cert } = require('firebase-admin/app');
const { getFirestore, Timestamp, FieldPath } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getStorage } = require('firebase-admin/storage');

const { generateHomes, makeRandom } = require('./homes'); // makeRandom gives each home its own picture colors
const { placeholderPhotos } = require('./placeholder');

const args = process.argv.slice(2);
const onEmulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
const projectId = process.env.GCLOUD_PROJECT || 'housebusiness';
const bucketName = process.env.STORAGE_BUCKET
  || (onEmulator ? `${projectId}.appspot.com` : 'housebusiness.firebasestorage.app');
const storageHost = onEmulator
  ? `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}`
  : 'https://firebasestorage.googleapis.com';

const SELLERS = [
  { uid: 'seed-seller-1', name: 'Maria Lopez', email: 'seller1@example.com' },
  { uid: 'seed-seller-2', name: 'James Carter', email: 'seller2@example.com' },
  { uid: 'seed-seller-3', name: 'Priya Shah', email: 'seller3@example.com' },
  { uid: 'seed-seller-4', name: 'Tom Becker', email: 'seller4@example.com' },
];
const BUYER = { uid: 'seed-buyer-1', name: 'Demo Buyer', email: 'demobuyer@example.com' };

// ---------- setup ----------

function start() {
  if (onEmulator) {
    initializeApp({ projectId, storageBucket: bucketName });
    return;
  }
  if (!args.includes('--yes')) {
    console.log(`This writes to the real "${projectId}" project. Run it again with --yes to go ahead.`);
    process.exit(1);
  }
  const keyPath = path.join(__dirname, 'service-account.json');
  if (!fs.existsSync(keyPath)) {
    console.log('Missing seed/service-account.json.');
    console.log('Get it from Firebase console > Project settings > Service accounts > Generate new private key.');
    process.exit(1);
  }
  initializeApp({ credential: cert(require(keyPath)), storageBucket: bucketName });
}

function password() {
  if (process.env.SEED_PASSWORD) return process.env.SEED_PASSWORD;
  if (onEmulator) return 'demo1234';
  console.log('Set SEED_PASSWORD first. It is the password for the demo accounts (at least 6 characters).');
  process.exit(1);
}

// ---------- helpers ----------

const BASE32 = '0123456789bcdefghjkmnpqrstuvwxyz';

// Same as lib/core/geohash.dart.
function geohash(lat, lng, precision = 9) {
  let latR = [-90, 90];
  let lngR = [-180, 180];
  let out = '';
  let bit = 0;
  let ch = 0;
  let even = true;
  while (out.length < precision) {
    const range = even ? lngR : latR;
    const value = even ? lng : lat;
    const mid = (range[0] + range[1]) / 2;
    if (value >= mid) {
      ch = (ch << 1) | 1;
      range[0] = mid;
    } else {
      ch <<= 1;
      range[1] = mid;
    }
    even = !even;
    if (++bit === 5) {
      out += BASE32[ch];
      bit = 0;
      ch = 0;
    }
  }
  return out;
}

// Real photos from fetch_photos.js, sorted by kind. Returns null if they aren't downloaded,
// and then simple pictures are drawn instead.
function loadRealPhotos() {
  const read = (kind) => {
    const dir = path.join(__dirname, 'photos', kind);
    if (!fs.existsSync(dir)) return [];
    return fs.readdirSync(dir)
      .filter((f) => /\.(jpe?g|png)$/i.test(f))
      .sort()
      .map((f) => ({
        bytes: fs.readFileSync(path.join(dir, f)),
        contentType: /\.png$/i.test(f) ? 'image/png' : 'image/jpeg',
      }))
      .filter((p) => p.bytes.length < 5 * 1024 * 1024); // same limit as storage.rules
  };
  const photos = { exterior: read('exterior'), building: read('building'), living: read('living'), room: read('room') };
  return Object.values(photos).every((list) => list.length > 0) ? photos : null;
}

// Cover is the outside (a building for condos and apartments), then a living room, then another room.
// The lists are different lengths, so the mix changes from home to home.
function realPhotosFor(real, home, index) {
  const outside = home.type === 'condo' || home.type === 'apartment' ? real.building : real.exterior;
  return [
    outside[index % outside.length],
    real.living[index % real.living.length],
    real.room[index % real.room.length],
  ];
}

// Runs the jobs a few at a time so uploads don't take forever.
async function inBatches(items, size, job) {
  for (let i = 0; i < items.length; i += size) {
    await Promise.all(items.slice(i, i + size).map(job));
  }
}

// ---------- steps ----------

async function removeOldSeed(db, bucket) {
  const old = await db.collection('listings')
    .where(FieldPath.documentId(), '>=', 'seed-')
    .where(FieldPath.documentId(), '<', 'seed.')
    .get();
  // recursiveDelete also removes the slots under each listing.
  await inBatches(old.docs, 10, (doc) => db.recursiveDelete(doc.ref));
  await bucket.deleteFiles({ prefix: 'listing_photos/seed-' });
  console.log(`Removed ${old.size} old sample homes and their photos.`);
}

async function makeAccounts(db, auth) {
  const pass = password();
  const people = [...SELLERS.map((s) => ({ ...s, role: 'seller' })), { ...BUYER, role: 'buyer' }];
  const ready = [];
  for (const p of people) {
    // If someone already signed up with this email in the app, leave their account alone.
    const owner = await auth.getUserByEmail(p.email).catch(() => null);
    if (owner && owner.uid !== p.uid) {
      console.log(`Skipping ${p.email}, it already belongs to a real account (${owner.uid}).`);
      continue;
    }
    if (owner) {
      await auth.updateUser(p.uid, { password: pass, displayName: p.name });
    } else {
      await auth.createUser({ uid: p.uid, email: p.email, password: pass, displayName: p.name });
    }
    // Same shape the profile setup screen writes.
    const userRef = db.collection('users').doc(p.uid);
    const existing = await userRef.get();
    await userRef.set({
      name: p.name,
      role: p.role,
      photoUrl: null,
      createdAt: existing.exists ? existing.get('createdAt') : Timestamp.now(),
    });
    await userRef.collection('private').doc('contact').set({ email: p.email, phone: null });
    ready.push(p.email);
  }
  console.log(`Accounts ready: ${ready.join(', ')}`);
}

async function addHomes(db, bucket, homes) {
  const real = loadRealPhotos();
  console.log(real
    ? 'Using the real photos in seed/photos.'
    : 'No photos in seed/photos (run node fetch_photos.js), drawing simple pictures instead.');

  const now = Date.now();
  const day = 24 * 60 * 60 * 1000;

  await inBatches(homes, 6, async (home) => {
    const index = Number(home.id.slice(5)) - 1;
    const photos = real
      ? realPhotosFor(real, home, index)
      : placeholderPhotos(makeRandom(1000 + index), home.type)
          .map((bytes) => ({ bytes, contentType: 'image/png' }));

    // Same folder the app uploads to: listing_photos/{sellerId}/{listingId}/.
    const urls = [];
    for (let k = 0; k < photos.length; k++) {
      const ext = photos[k].contentType === 'image/png' ? 'png' : 'jpg';
      const filePath = `listing_photos/${home.sellerId}/${home.id}/photo-${k + 1}.${ext}`;
      // The token is what makes a Firebase download URL work, same as the app's getDownloadURL().
      const token = crypto.randomUUID();
      await bucket.file(filePath).save(photos[k].bytes, {
        contentType: photos[k].contentType,
        resumable: false,
        metadata: { metadata: { firebaseStorageDownloadTokens: token } },
      });
      urls.push(`${storageHost}/v0/b/${bucket.name}/o/${encodeURIComponent(filePath)}?alt=media&token=${token}`);
    }

    // Spread the listing dates over the last 60 days so "newest first" means something.
    const created = Timestamp.fromMillis(now - index * day - Math.floor((index * 7919) % 20) * 60 * 60 * 1000);
    const { id, location, ...fields } = home;
    const listingRef = db.collection('listings').doc(id);
    const batch = db.batch();
    batch.set(listingRef, {
      ...fields,
      location: location && { ...location, geohash: geohash(location.lat, location.lng) },
      photos: urls,
      createdAt: created,
      updatedAt: created,
    });

    // A few open viewing times over the next two weeks for published homes.
    if (home.status === 'published') {
      const days = new Set([2 + (index % 5), 6 + (index % 7)]);
      for (const d of days) {
        const startAt = new Date(now + d * day);
        startAt.setHours([10, 13, 17][index % 3], [0, 30][index % 2], 0, 0);
        batch.set(listingRef.collection('slots').doc(), {
          start: Timestamp.fromDate(startAt),
          end: Timestamp.fromDate(new Date(startAt.getTime() + 30 * 60 * 1000)),
          status: 'open',
        });
      }
    }
    await batch.commit();
    process.stdout.write('.');
  });
  console.log(`\nAdded ${homes.length} homes.`);
}

async function summary(db) {
  const snap = await db.collection('listings')
    .where(FieldPath.documentId(), '>=', 'seed-')
    .where(FieldPath.documentId(), '<', 'seed.')
    .get();
  const count = (key) => snap.docs.reduce((m, d) => ({ ...m, [d.get(key)]: (m[d.get(key)] || 0) + 1 }), {});
  console.log('By status:', count('status'));
  console.log('By city:', count('city'));
  console.log('By type:', count('type'));
  const prices = snap.docs.map((d) => d.get('price')).sort((a, b) => a - b);
  console.log(`Prices: $${prices[0].toLocaleString('en-US')} to $${prices.at(-1).toLocaleString('en-US')}`);
}

async function main() {
  start();
  const db = getFirestore();
  const bucket = getStorage().bucket();
  console.log(`Project: ${projectId}${onEmulator ? ' (emulator)' : ''}, bucket: ${bucket.name}`);

  await removeOldSeed(db, bucket);
  if (args.includes('--reset')) return;

  const homes = generateHomes({ count: 60, sellerIds: SELLERS.map((s) => s.uid) });
  // Saved so the Similar Homes test later can use the exact same homes.
  fs.writeFileSync(path.join(__dirname, 'homes.json'), JSON.stringify(homes, null, 2) + '\n');

  await makeAccounts(db, getAuth());
  await addHomes(db, bucket, homes);
  await summary(db);
  console.log(`Done. Log in as ${SELLERS[0].email} (seller) or ${BUYER.email} (buyer) with SEED_PASSWORD.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
