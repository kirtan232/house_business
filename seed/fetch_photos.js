// Downloads the sample home photos from Wikimedia Commons into seed/photos/.
// Every photo here is CC0 or public domain, so it can be used with no copyright limits.
// The license is checked again when downloading, and anything else is skipped.
//
//   node fetch_photos.js
//
// The photos were picked by hand so every one looks like a real listing photo.
const fs = require('fs');
const path = require('path');

const PHOTOS = {
  // Outside of houses and townhomes. Used as the cover.
  exterior: [
    'File:Vintage House in a City (Unsplash).jpg',
    'File:White-house-spring (Unsplash).jpg',
    'File:Cozy white house (Unsplash).jpg',
    'File:Brown house blue roof (Unsplash).jpg',
    'File:Cozy Cottage Home (Unsplash).jpg',
    'File:Cherrydale Bungalow 1.jpg',
    'File:Cherrydale Bungalow 2.jpg',
    'File:Brick House Clifford Dec 08.JPG',
  ],
  // Outside of condo and apartment buildings. Used as the cover.
  building: [
    'File:Colorful apartment building (Unsplash).jpg',
    'File:Apartment complex (Unsplash).jpg',
    'File:Brown apartment building (Unsplash).jpg',
    'File:Red apartment building (Unsplash).jpg',
    'File:Apartment building balconies (Unsplash).jpg',
  ],
  // Second photo.
  living: [
    'File:Living room (Unsplash).jpg',
    'File:Home Sweet Home Pt. 6 (Unsplash).jpg',
    'File:Home Sweet Home Pt. 4 (Unsplash).jpg',
    'File:Cozy interior with a sofa (Unsplash).jpg',
    'File:Coffee tables in front of a comfy sofa (Unsplash).jpg',
    'File:Bookshelf and blue couch (Unsplash).jpg',
  ],
  // Third photo: kitchens, bedrooms, and dining rooms.
  room: [
    'File:Blue white kitchen interior (Unsplash).jpg',
    'File:Kitchen (Unsplash).jpg',
    'File:Kitchen interior design.jpg',
    'File:New Home (Unsplash).jpg',
    'File:NY loft bedroom (Unsplash).jpg',
    'File:Hotel bedroom windows (Unsplash).jpg',
    'File:24-03-142-dining-room.jpg',
  ],
};

const FREE = /^(cc0|public domain|pd\b|pd-)/i;
const HEADERS = { 'User-Agent': 'HouseBusinessSeed/1.0 (student project)' };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function lookUp(titles) {
  const url = new URL('https://commons.wikimedia.org/w/api.php');
  const params = {
    action: 'query', format: 'json', titles: titles.join('|'),
    prop: 'imageinfo', iiprop: 'url|extmetadata', iiurlwidth: '1280', // 1280 wide is plenty for a phone
  };
  Object.entries(params).forEach(([k, v]) => url.searchParams.set(k, v));
  const res = await fetch(url, { headers: HEADERS });
  if (!res.ok) throw new Error(`Commons API said ${res.status}`);
  const pages = Object.values((await res.json()).query.pages);
  return new Map(pages.map((p) => [p.title, p.imageinfo?.[0]]));
}

async function main() {
  const root = path.join(__dirname, 'photos');
  const all = Object.values(PHOTOS).flat();
  const info = await lookUp(all.map((t) => t.replace(/_/g, ' ')));
  const credits = ['# Photo credits', '', 'All photos are from Wikimedia Commons and are CC0 or public domain.', ''];

  for (const [kind, titles] of Object.entries(PHOTOS)) {
    const dir = path.join(root, kind);
    fs.mkdirSync(dir, { recursive: true });
    credits.push(`## ${kind}`, '');
    for (let i = 0; i < titles.length; i++) {
      const meta = info.get(titles[i]);
      const license = meta?.extmetadata?.LicenseShortName?.value || 'unknown';
      if (!meta || !FREE.test(license)) {
        console.log(`Skipping ${titles[i]} (license: ${license})`);
        continue;
      }
      const file = path.join(dir, `${String(i + 1).padStart(2, '0')}.jpg`);
      if (!fs.existsSync(file)) {
        const res = await fetch(meta.thumburl, { headers: HEADERS });
        if (!res.ok) {
          console.log(`Could not download ${titles[i]} (${res.status})`);
          continue;
        }
        fs.writeFileSync(file, Buffer.from(await res.arrayBuffer()));
        await sleep(1000); // be polite to Wikimedia
      }
      credits.push(`* ${kind}/${path.basename(file)} - [${titles[i].slice(5)}](${meta.descriptionurl}) - ${license}`);
    }
    credits.push('');
  }
  fs.writeFileSync(path.join(root, 'CREDITS.md'), credits.join('\n'));
  console.log('Photos are in seed/photos. Credits are in seed/photos/CREDITS.md.');
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
