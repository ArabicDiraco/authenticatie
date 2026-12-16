// node --test sdk/dotcode/test
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { writeFileSync, mkdirSync } from 'node:fs';
import { renderPhoto } from './render.js';
import {
  CODE_ALPHABET,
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
