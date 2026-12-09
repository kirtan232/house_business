// Makes the ground truth for testing Similar Homes: node make_ground_truth.js
//
// For each published sample home, it lists the other homes a buyer would really compare it with.
// This uses its own simple rule, separate from the app's scoring, so the app isn't grading itself:
//   same city, same kind of home (house/townhouse vs condo/apartment),
//   price within 30%, and beds within 1.
// The result is saved in similar_ground_truth.json. You can open it and fix any pair by hand.
const fs = require('fs');
const path = require('path');

const homes = require('./homes.json').filter((h) => h.status === 'published');

const kind = (type) => (type === 'house' || type === 'townhouse' ? 'house' : 'flat');

function buyerWouldCompare(a, b) {
  return a.city === b.city
    && kind(a.type) === kind(b.type)
    && Math.abs(a.price - b.price) <= 0.3 * a.price
    && Math.abs(a.beds - b.beds) <= 1;
}

const truth = {};
for (const home of homes) {
  truth[home.id] = homes.filter((other) => other.id !== home.id && buyerWouldCompare(home, other)).map((o) => o.id);
}

fs.writeFileSync(path.join(__dirname, 'similar_ground_truth.json'), JSON.stringify(truth, null, 2) + '\n');
const counts = Object.values(truth).map((list) => list.length);
console.log(`Ground truth for ${homes.length} homes.`);
console.log(`Homes with 3 or more good matches: ${counts.filter((c) => c >= 3).length}`);
console.log(`Average good matches per home: ${(counts.reduce((a, b) => a + b, 0) / counts.length).toFixed(1)}`);
