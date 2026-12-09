// Makes the 60 sample homes. The same seed number always gives the same homes,
// so the data (and the Similar Homes test results later) can be repeated.
//
// Price = $ per sq ft for the city x sq ft, then adjusted for type, age, and lot size,
// plus up to 8% random noise. That gives Similar Homes real patterns to find.

// Small seeded random number generator (mulberry32).
function makeRandom(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const CITIES = [
  { city: 'Atlanta', lat: 33.7756, lng: -84.3860, zips: ['30308', '30309', '30312'], perSqft: 330 },
  { city: 'Decatur', lat: 33.7748, lng: -84.2963, zips: ['30030', '30033'], perSqft: 300 },
  { city: 'Marietta', lat: 33.9526, lng: -84.5499, zips: ['30060', '30062', '30064'], perSqft: 210 },
  { city: 'Smyrna', lat: 33.8839, lng: -84.5144, zips: ['30080', '30082'], perSqft: 235 },
  { city: 'Alpharetta', lat: 34.0754, lng: -84.2941, zips: ['30004', '30009'], perSqft: 260 },
];

// Same list as amenityOptions in lib/models/listing.dart.
const AMENITIES = ['Garage', 'Pool', 'Yard', 'Basement', 'Fireplace', 'Central air', 'Laundry',
  'Pets allowed', 'New roof', 'Solar'];

const STREETS = ['Peachtree St', 'Oak Ridge Dr', 'Magnolia Ave', 'Ponce de Leon Ave', 'Church St',
  'Maple Ln', 'Dogwood Way', 'Highland Ave', 'Roswell Rd', 'Lakeview Dr', 'Pine Hollow Ct',
  'Mill Creek Rd', 'Juniper St', 'Cedar Bluff Ln', 'Briarcliff Rd'];

const TYPES = {
  house: { weight: 0.55, sqft: [1400, 3600], beds: [3, 5], factor: 1.0, lot: [0.15, 0.8] },
  townhouse: { weight: 0.2, sqft: [1200, 2400], beds: [2, 4], factor: 0.95, lot: [0.03, 0.08] },
  condo: { weight: 0.2, sqft: [700, 1600], beds: [1, 3], factor: 1.05, lot: null },
  apartment: { weight: 0.05, sqft: [550, 1100], beds: [1, 2], factor: 0.9, lot: null },
};

const TYPE_WORD = { house: 'house', townhouse: 'townhome', condo: 'condo', apartment: 'apartment' };
const OPENERS = ['Bright', 'Updated', 'Charming', 'Spacious', 'Cozy', 'Modern', 'Classic', 'Move-in ready'];

function generateHomes({ count = 60, seed = 2026, sellerIds }) {
  const rand = makeRandom(seed);
  const between = (lo, hi) => lo + rand() * (hi - lo);
  const intBetween = (lo, hi) => Math.floor(between(lo, hi + 1));
  const pick = (list) => list[Math.floor(rand() * list.length)];
  const pickType = () => {
    let r = rand();
    for (const [type, info] of Object.entries(TYPES)) {
      if ((r -= info.weight) <= 0) return type;
    }
    return 'house';
  };

  const homes = [];
  for (let i = 0; i < count; i++) {
    const area = CITIES[i % CITIES.length];
    const type = pickType();
    const t = TYPES[type];

    const sqft = Math.round(between(...t.sqft) / 10) * 10;
    // Bigger homes get more bedrooms, inside the range for that type.
    const sizeShare = (sqft - t.sqft[0]) / (t.sqft[1] - t.sqft[0]);
    const beds = Math.min(t.beds[1], Math.max(t.beds[0], Math.round(t.beds[0] + sizeShare * (t.beds[1] - t.beds[0]) + between(-0.5, 0.5))));
    const baths = Math.max(1, beds - 1 + pick([0, 0.5, 1]));
    const yearBuilt = type === 'condo' || type === 'apartment' ? intBetween(1985, 2024) : intBetween(1950, 2024);
    const lotSize = t.lot ? Math.round(between(...t.lot) * 100) / 100 : null;

    // The price model. Newer homes and bigger lots cost a bit more.
    const ageFactor = 1 + (yearBuilt - 1990) * 0.003;
    const lotFactor = lotSize ? 1 + Math.min(lotSize, 0.8) * 0.15 : 1;
    const noise = between(0.92, 1.08);
    let price = area.perSqft * sqft * t.factor * ageFactor * lotFactor * noise;
    price = Math.round(price / 5000) * 5000;
    if (rand() < 0.5) price -= 100; // "$349,900" style prices

    const amenities = AMENITIES.filter((a) => {
      if (a === 'Garage') return type !== 'apartment' && rand() < (type === 'house' ? 0.8 : 0.4);
      if (a === 'Yard') return type === 'house' && rand() < 0.85;
      if (a === 'Basement') return type === 'house' && rand() < 0.35;
      if (a === 'Pool') return rand() < 0.12;
      if (a === 'Solar') return rand() < 0.08;
      if (a === 'New roof') return (type === 'house' || type === 'townhouse') && yearBuilt < 2000 && rand() < 0.4;
      return rand() < 0.45;
    });

    const zip = pick(area.zips);
    const street = `${intBetween(100, 4999)} ${pick(STREETS)}`;
    const lat = area.lat + between(-0.025, 0.025);
    const lng = area.lng + between(-0.025, 0.025);
    const opener = pick(OPENERS);
    const feature = amenities.includes('Pool') ? 'with pool'
      : amenities.includes('Yard') ? 'with big yard'
      : amenities.includes('Garage') ? 'with garage'
      : `in ${area.city}`;

    const home = {
      id: `seed-${String(i + 1).padStart(3, '0')}`,
      sellerId: sellerIds[i % sellerIds.length],
      // Mostly published, with a few drafts and sold homes so every tab has something.
      status: i % 20 === 7 ? 'draft' : i % 20 === 13 ? 'sold' : 'published',
      title: `${opener} ${beds} bed ${TYPE_WORD[type]} ${feature}`,
      description: [
        `${opener} ${beds} bedroom, ${baths} bath ${TYPE_WORD[type]} in ${area.city}.`,
        `About ${sqft.toLocaleString('en-US')} sq ft, built in ${yearBuilt}.`,
        amenities.length ? `Has ${amenities.slice(0, 3).join(', ').toLowerCase()}.` : '',
        'Message the seller to book a viewing.',
      ].filter(Boolean).join(' '),
      price,
      type,
      beds,
      baths,
      sqft,
      yearBuilt,
      lotSize,
      address: street,
      city: area.city,
      zip,
      location: { lat: Math.round(lat * 1e6) / 1e6, lng: Math.round(lng * 1e6) / 1e6 },
      amenities,
    };

    // Some missing data on purpose, like real listings. The app and Similar Homes have to handle it.
    if (i % 15 === 4) home.yearBuilt = null;
    if (i % 23 === 9) home.sqft = null;
    if (i % 29 === 17) { // address the geocoder couldn't find
      home.address = null;
      home.location = null;
    }
    homes.push(home);
  }
  return homes;
}

module.exports = { generateHomes, makeRandom, CITIES, AMENITIES };
