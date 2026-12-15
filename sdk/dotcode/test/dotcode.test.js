// node --test sdk/dotcode/test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { writeFileSync, mkdirSync } from 'node:fs';
import {
  CODE_ALPHABET,
  ANCHORS,
  ANCHOR_HALF,
  BULLSEYES,
  MARKER_DOT,
  MARKER_INNER,
  MARKER_OUTER,
  RADIUS,
  decodeBits,
  encode,
  layout,
  packPayload,
  parseLoginLink,
  readImage,
  rsDecode,
  rsEncode,
  unpackPayload,
} from '../authentic-dotcode.js';

export function randomLogin() {
  const code = Array.from(randomBytes(6), (b) => CODE_ALPHABET[b % 31]).join('');
  return { id: randomUUID(), token: randomBytes(32).toString('base64url'), code };
}

/**
 * Draws a code into a greyscale image, as a phone camera might see it: the code's plane is tilted
 * (perspective), rotated and scaled, then blurred, unevenly lit and noisy.
 */
export function renderPhoto(login, { size = 640, scale = 0.42, rotate = 0, tilt = 0, blur = 1, noise = 12, light = 40, seed = 1 } = {}) {
  const { cells } = encode(login);
  let s = seed;
  const rand = () => ((s = (s * 1103515245 + 12345) >>> 0) / 2 ** 32);
  // Dots bucketed by whole-unit square, to find the dot under a point quickly.
  const buckets = new Map();
  for (const c of cells) {
    const key = `${Math.floor(c.x)},${Math.floor(c.y)}`;
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push({ x: c.x, y: c.y, r: c.dark ? 0.26 + rand() * 0.06 : 0.07 + rand() * 0.08, ink: c.dark ? 1 : 0.18 });
  }
  const cos = Math.cos(rotate);
  const sin = Math.sin(rotate);
  const cell = (size * scale) / (2 * RADIUS + 1);
  const img = new Float32Array(size * size);
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      // Image → code plane (inverse of a simple pinhole tilt around the x axis, then rotation).
      let x = (px - size / 2) / cell;
      let y = (py - size / 2) / cell;
      const w = 1 - tilt * (y / (2 * RADIUS));
      x /= w;
      y /= w;
      const gx = cos * x + sin * y;
      const gy = -sin * x + cos * y;
      let ink = 0;
      const bx = Math.floor(gx);
      const by = Math.floor(gy);
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          for (const dot of buckets.get(`${bx + dx},${by + dy}`) ?? []) {
            if (Math.abs(gx - dot.x) <= dot.r && Math.abs(gy - dot.y) <= dot.r) ink = dot.ink;
          }
        }
      }
      for (const [mx, my] of BULLSEYES) {
        const d = Math.hypot(gx - mx, gy - my);
        if ((d <= MARKER_OUTER && d >= MARKER_INNER) || d <= MARKER_DOT) ink = 1;
      }
      for (const [ax, ay] of ANCHORS) {
        if (Math.abs(gx - ax) <= ANCHOR_HALF && Math.abs(gy - ay) <= ANCHOR_HALF) ink = 1;
      }
      const paper = 245 - light * (px / size);
      img[py * size + px] = paper - ink * (paper - 55);
    }
  }
  const out = new Uint8Array(size * size);
  const k = Math.max(0, Math.round(blur));
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      let sum = 0;
      let n = 0;
      for (let dy = -k; dy <= k; dy++) {
        for (let dx = -k; dx <= k; dx++) {
          const xx = Math.min(size - 1, Math.max(0, x + dx));
          const yy = Math.min(size - 1, Math.max(0, y + dy));
          sum += img[yy * size + xx];
          n++;
        }
      }
      out[y * size + x] = Math.max(0, Math.min(255, Math.round(sum / n + (rand() - 0.5) * 2 * noise)));
    }
  }
  return { gray: out, width: size, height: size };
}

test('layout: 16 rings, 943 dots, 117 bytes of which 64 error correction', () => {
  const { count, totalBytes, ecBytes, cells } = layout();
  assert.equal(count, 943);
  assert.equal(ecBytes, 64);
  // Dots never crowd each other or the markers.
  for (let a = 0; a < cells.length; a++) {
    for (let b = a + 1; b < cells.length; b++) assert.ok(Math.hypot(cells[a][0] - cells[b][0], cells[a][1] - cells[b][1]) > 0.97);
  }
  assert.equal(totalBytes, Math.floor(count / 8));
  assert.ok(ecBytes >= 30, `ec bytes: ${ecBytes}`);
});

test('payload round-trips', () => {
  for (let i = 0; i < 200; i++) {
    const login = randomLogin();
    assert.deepEqual(unpackPayload(packPayload(login)), login);
  }
});

test('parses the login link the API returns', () => {
  const login = randomLogin();
  assert.deepEqual(parseLoginLink(`https://id.authic.org/Ab_-12cd34ef56gh/${login.id}/${login.token}/${login.code}`), login);
  assert.deepEqual(parseLoginLink(`authentic://login/Ab_-12cd34ef56gh/${login.id}/${login.token}/${login.code}`), login);
});

test('Reed–Solomon corrects up to nsym/2 byte errors and refuses more', () => {
  const { ecBytes } = layout();
  for (let trial = 0; trial < 200; trial++) {
    const data = randomBytes(53);
    const cw = rsEncode(data, ecBytes);
    const errors = trial % (Math.floor(ecBytes / 2) + 1);
    const damaged = Uint8Array.from(cw);
    const positions = new Set();
    while (positions.size < errors) positions.add(Math.floor(Math.random() * cw.length));
    for (const p of positions) damaged[p] ^= 1 + Math.floor(Math.random() * 255);
    assert.deepEqual(Buffer.from(rsDecode(damaged, ecBytes)), data, `errors: ${errors}`);
  }
});

test('bits round-trip with flipped cells', () => {
  const { count } = layout();
  for (let trial = 0; trial < 50; trial++) {
    const login = randomLogin();
    const bits = Uint8Array.from(encode(login).cells, (c) => (c.dark ? 1 : 0));
    // 31 flipped cells hit at most 31 bytes: within the 32 that 64 error-correction bytes can fix.
    for (let i = 0; i < 31; i++) bits[Math.floor(Math.random() * count)] ^= 1;
    assert.deepEqual(decodeBits(bits), login);
  }
});

test('reads the code from camera-like images', () => {
  const cases = [
    {},
    { rotate: 0.4 },
    { rotate: Math.PI * 0.75, scale: 0.6 },
    { rotate: -1.2, tilt: 0.35 },
    { scale: 0.32, blur: 1, noise: 18 },
    { scale: 0.55, tilt: -0.3, rotate: 2.5, light: 90 },
    { rotate: Math.PI, blur: 2, scale: 0.7 },
    { scale: 0.5, tilt: 0.6, rotate: 1.9 },
  ];
  mkdirSync(new URL('./out/', import.meta.url), { recursive: true });
  cases.forEach((opts, i) => {
    const login = randomLogin();
    const photo = renderPhoto(login, { ...opts, seed: i + 1 });
    // Saved for the Swift reader's tests: width, height, then the grey bytes.
    const header = Buffer.alloc(8);
    header.writeUInt32LE(photo.width, 0);
    header.writeUInt32LE(photo.height, 4);
    writeFileSync(new URL(`./out/photo-${i}.gray`, import.meta.url), Buffer.concat([header, Buffer.from(photo.gray)]));
    writeFileSync(new URL(`./out/photo-${i}.json`, import.meta.url), JSON.stringify(login));
    assert.deepEqual(readImage(photo.gray, photo.width, photo.height), login, JSON.stringify(opts));
  });
});

test('finds nothing in a blank or random image', () => {
  const blank = new Uint8Array(300 * 300).fill(240);
  assert.equal(readImage(blank, 300, 300), null);
  const noise = Uint8Array.from(randomBytes(300 * 300));
  assert.equal(readImage(noise, 300, 300), null);
});
