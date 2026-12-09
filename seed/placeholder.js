// Draws simple house pictures as PNG files, so the seed data needs no outside images.
// Only uses Node's built in zlib. Each home gets its own colors.
const zlib = require('zlib');

const W = 800;
const H = 600;

// ---------- tiny PNG writer ----------

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}

function encodePng(pixels) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(W, 0);
  header.writeUInt32BE(H, 4);
  header[8] = 8; // bits per channel
  header[9] = 2; // RGB
  // Each row starts with filter type 0.
  const raw = Buffer.alloc((W * 3 + 1) * H);
  for (let y = 0; y < H; y++) {
    pixels.copy(raw, y * (W * 3 + 1) + 1, y * W * 3, (y + 1) * W * 3);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- drawing ----------

class Canvas {
  constructor() {
    this.px = Buffer.alloc(W * H * 3);
  }
  set(x, y, [r, g, b]) {
    if (x < 0 || y < 0 || x >= W || y >= H) return;
    const i = (y * W + x) * 3;
    this.px[i] = r; this.px[i + 1] = g; this.px[i + 2] = b;
  }
  rect(x0, y0, x1, y1, color) {
    for (let y = Math.max(0, y0); y < Math.min(H, y1); y++) {
      for (let x = Math.max(0, x0); x < Math.min(W, x1); x++) this.set(x, y, color);
    }
  }
  // Fades from one color at the top to another at the bottom.
  gradient(y0, y1, top, bottom) {
    for (let y = y0; y < y1; y++) {
      const t = (y - y0) / Math.max(1, y1 - y0 - 1);
      const c = top.map((v, k) => Math.round(v + (bottom[k] - v) * t));
      this.rect(0, y, W, y + 1, c);
    }
  }
  // Roof: a triangle with its point at the top.
  triangle(cx, top, halfWidth, bottom, color) {
    for (let y = top; y < bottom; y++) {
      const half = Math.round(((y - top) / (bottom - top)) * halfWidth);
      this.rect(cx - half, y, cx + half, y + 1, color);
    }
  }
  png() {
    return encodePng(this.px);
  }
}

const shade = (c, f) => c.map((v) => Math.max(0, Math.min(255, Math.round(v * f))));

const WALLS = [[232, 221, 203], [196, 214, 226], [238, 238, 232], [214, 196, 178], [190, 205, 186], [226, 206, 190]];
const ROOFS = [[92, 64, 51], [70, 72, 80], [120, 60, 50], [60, 80, 70]];
const DOORS = [[150, 40, 40], [30, 60, 110], [40, 90, 70], [60, 50, 45]];

function exterior(rand, type) {
  const c = new Canvas();
  const wall = WALLS[Math.floor(rand() * WALLS.length)];
  const roof = ROOFS[Math.floor(rand() * ROOFS.length)];
  const door = DOORS[Math.floor(rand() * DOORS.length)];
  c.gradient(0, 380, [120, 175, 230], [205, 228, 245]); // sky
  c.gradient(380, H, [110, 165, 90], [80, 130, 65]); // grass

  if (type === 'condo' || type === 'apartment') {
    // A taller building with rows of windows.
    c.rect(220, 90, 580, 470, wall);
    for (let row = 0; row < 5; row++) {
      for (let col = 0; col < 4; col++) {
        c.rect(245 + col * 85, 115 + row * 65, 295 + col * 85, 160 + row * 65, [170, 200, 225]);
      }
    }
    c.rect(370, 420, 430, 470, door);
  } else {
    const wide = type === 'townhouse' ? 150 : 210;
    c.rect(400 - wide, 250, 400 + wide, 470, wall);
    c.triangle(400, 140, wide + 30, 252, roof);
    c.rect(370, 370, 430, 470, door);
    c.rect(400 - wide + 35, 300, 400 - wide + 115, 360, [170, 200, 225]);
    c.rect(400 + wide - 115, 300, 400 + wide - 35, 360, [170, 200, 225]);
    if (type === 'townhouse') {
      // Neighbors on each side.
      c.rect(60, 270, 245, 470, shade(wall, 0.85));
      c.rect(555, 270, 740, 470, shade(wall, 0.9));
    }
  }
  c.rect(0, 470, W, 480, [150, 150, 145]); // sidewalk
  return c.png();
}

function livingRoom(rand) {
  const c = new Canvas();
  const wall = WALLS[Math.floor(rand() * WALLS.length)];
  c.rect(0, 0, W, 420, wall);
  c.gradient(420, H, [160, 120, 85], [120, 85, 60]); // wood floor
  c.rect(470, 70, 700, 300, [180, 210, 235]); // window
  c.rect(580, 70, 590, 300, shade(wall, 0.8));
  const sofa = DOORS[Math.floor(rand() * DOORS.length)];
  c.rect(90, 330, 420, 440, shade(sofa, 1.3));
  c.rect(90, 290, 420, 340, shade(sofa, 1.1));
  c.rect(470, 400, 640, 430, [90, 70, 55]); // coffee table
  return c.png();
}

function kitchen(rand) {
  const c = new Canvas();
  const wall = WALLS[Math.floor(rand() * WALLS.length)];
  const cabinet = rand() < 0.5 ? [245, 245, 242] : [70, 85, 100];
  c.rect(0, 0, W, 380, wall);
  c.gradient(380, H, [200, 200, 195], [170, 170, 165]); // tile floor
  c.rect(40, 60, 760, 190, cabinet); // upper cabinets
  for (let x = 40; x < 760; x += 120) c.rect(x, 60, x + 4, 190, shade(cabinet, 0.8));
  c.rect(40, 290, 760, 310, [90, 90, 95]); // counter
  c.rect(40, 310, 760, 450, cabinet); // lower cabinets
  c.rect(330, 220, 470, 290, [180, 210, 235]); // window over the sink
  return c.png();
}

// Three photos for one home: outside first (the cover), then the living room and the kitchen.
function placeholderPhotos(rand, type) {
  return [exterior(rand, type), livingRoom(rand), kitchen(rand)];
}

module.exports = { placeholderPhotos };
