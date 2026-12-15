// AUTHENTIC Dot Code, version 3: reference encoder and reader. Zero dependencies, runs in Node and browsers.
// The spec is docs/DOT-CODE.md; Authenticatie/Approvals/DotCode.swift is the app's reader and must
// stay bit-for-bit compatible with this file.
//
// A round disc of dots on concentric rings, centre (0, 0), in units of about one dot pitch:
//   - RINGS rings, ring i at radius RING_FIRST + RING_STEP·i, with round(2π·r) dots evenly around it,
//     starting at the top; odd rings are turned by half a dot so neighbouring rings interlock;
//   - two bullseye markers, top left (−MARKER, −MARKER) and bottom right (MARKER, MARKER): a ring
//     (outer radius 3.5, inner 2.5) around a centre dot (radius 1.5), so a line through a marker reads
//     dark:light:dark:light:dark = 1:1:3:1:1;
//   - two anchors, top right and bottom left: solid squares of side 2·ANCHOR_HALF. The reader finds
//     the bullseyes first, then looks for the anchors where the bullseyes say they should be;
//   - ring dots near a marker or anchor carry no data; the middle (inside the first ring) holds the
//     AUTHENTIC mark;
//   - every other ring dot is one bit: dark = 1, pale = 0. Dots are small squares ("pixels").
// Bits are whitened, spread over the disc, and protected by Reed–Solomon (GF(256), poly 0x11d).

export const VERSION = 3;
export const RADIUS = 19;
export const MARKER = 12;
export const MARKER_OUTER = 3.5;
export const MARKER_INNER = 2.5;
export const MARKER_DOT = 1.5;
/** Half the side of an anchor square. */
export const ANCHOR_HALF = 1.1;
/** Cells within this distance of a marker or anchor centre carry no data. */
export const MARKER_CLEAR = 4.6;
export const RINGS = 16;
export const RING_FIRST = 4.2;
export const RING_STEP = 0.98;
export const PAYLOAD_BYTES = 53;
export const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
/** The four corner points, clockwise from top left: bullseye, anchor, bullseye, anchor. */
export const MARKERS = [
  [-MARKER, -MARKER],
  [MARKER, -MARKER],
  [MARKER, MARKER],
  [-MARKER, MARKER],
];
export const BULLSEYES = [MARKERS[0], MARKERS[2]];
export const ANCHORS = [MARKERS[1], MARKERS[3]];

// ---------- Layout ----------

let layoutCache = null;

/** Data cells in reading order (ring by ring from the inside, clockwise from the top), and the derived sizes. */
export function layout() {
  if (layoutCache) return layoutCache;
  const cells = [];
  for (let i = 0; i < RINGS; i++) {
    const r = RING_FIRST + RING_STEP * i;
    const n = Math.round(2 * Math.PI * r);
    const turn = i % 2 === 1 ? Math.PI / n : 0;
    for (let j = 0; j < n; j++) {
      const a = -Math.PI / 2 + turn + (2 * Math.PI * j) / n;
      const x = r * Math.cos(a);
      const y = r * Math.sin(a);
      if (MARKERS.some(([mx, my]) => Math.hypot(x - mx, y - my) <= MARKER_CLEAR)) continue;
      cells.push([x, y]);
    }
  }
  const count = cells.length;
  const totalBytes = Math.floor(count / 8);
  const ecBytes = totalBytes - PAYLOAD_BYTES;
  // Bit k sits in cell (k * stride) mod count: neighbouring bits land far apart on the disc.
  let stride = Math.floor(count * 0.618);
  while (gcd(stride, count) !== 1) stride++;
  const whiten = new Uint8Array(count);
  let state = 0x41555448; // "AUTH"
  for (let k = 0; k < count; k++) {
    state ^= state << 13;
    state >>>= 0;
    state ^= state >>> 17;
    state ^= state << 5;
    state >>>= 0;
    whiten[k] = state >>> 31;
  }
  layoutCache = { cells, count, totalBytes, ecBytes, stride, whiten };
  return layoutCache;
}

function gcd(a, b) {
  while (b) [a, b] = [b, a % b];
  return a;
}

// ---------- Payload ----------

/** Login request id (UUID), scan token (base64url of 32 bytes) and six-character code → 53 bytes. */
export function packPayload({ id, token, code }) {
  const hex = String(id).replace(/-/g, '').toLowerCase();
  if (!/^[0-9a-f]{32}$/.test(hex)) throw new Error('invalid id');
  const tokenBytes = base64UrlDecode(token);
  if (tokenBytes.length !== 32 || base64UrlEncode(tokenBytes) !== token) throw new Error('invalid token');
  if (!/^[A-Z2-9]{6}$/.test(code) || [...code].some((c) => !CODE_ALPHABET.includes(c))) throw new Error('invalid code');
  let packed = 0;
  for (const c of code) packed = packed * 31 + CODE_ALPHABET.indexOf(c);
  const out = new Uint8Array(PAYLOAD_BYTES);
  out[0] = VERSION;
  for (let i = 0; i < 16; i++) out[1 + i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  out.set(tokenBytes, 17);
  out[49] = (packed >>> 24) & 0xff;
  out[50] = (packed >>> 16) & 0xff;
  out[51] = (packed >>> 8) & 0xff;
  out[52] = packed & 0xff;
  return out;
}

export function unpackPayload(bytes) {
  if (bytes.length !== PAYLOAD_BYTES || bytes[0] !== VERSION) return null;
  const hex = [...bytes.slice(1, 17)].map((b) => b.toString(16).padStart(2, '0')).join('');
  const id = `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
  const token = base64UrlEncode(bytes.slice(17, 49));
  let packed = ((bytes[49] << 24) | (bytes[50] << 16) | (bytes[51] << 8) | bytes[52]) >>> 0;
  if (packed >= 31 ** 6) return null;
  let code = '';
  for (let i = 0; i < 6; i++) {
    code = CODE_ALPHABET[packed % 31] + code;
    packed = Math.floor(packed / 31);
  }
  return { id, token, code };
}

/** Parses a "Log in with AUTHENTIC" link: https://id.authic.org/{hash}/{id}/{token}/{code} or authentic://login/…. */
export function parseLoginLink(link) {
  const m = /^(?:https:\/\/[^/]+|authentic:\/\/login)\/([A-Za-z0-9_-]+)\/([0-9a-fA-F-]{36})\/([A-Za-z0-9_-]+)\/([A-Z0-9]{6})$/.exec(String(link).trim());
  return m ? { id: m[2], token: m[3], code: m[4] } : null;
}

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

function base64UrlEncode(bytes) {
  let out = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const n = (bytes[i] << 16) | ((bytes[i + 1] ?? 0) << 8) | (bytes[i + 2] ?? 0);
    const chars = Math.min(4, Math.ceil(((bytes.length - i) * 8) / 6));
    for (let j = 0; j < chars; j++) out += B64[(n >>> (18 - 6 * j)) & 63];
  }
  return out;
}

function base64UrlDecode(text) {
  const out = [];
  let acc = 0;
  let bits = 0;
  for (const c of String(text)) {
    const v = B64.indexOf(c);
    if (v < 0) throw new Error('invalid base64url');
    acc = (acc << 6) | v;
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out.push((acc >>> bits) & 0xff);
    }
  }
  return new Uint8Array(out);
}

// ---------- Reed–Solomon over GF(256), primitive polynomial 0x11d, generator 2, first root α⁰ ----------

const EXP = new Uint8Array(512);
const LOG = new Uint8Array(256);
{
  let x = 1;
  for (let i = 0; i < 255; i++) {
    EXP[i] = x;
    LOG[x] = i;
    x <<= 1;
    if (x & 0x100) x ^= 0x11d;
  }
  for (let i = 255; i < 512; i++) EXP[i] = EXP[i - 255];
}
const mul = (a, b) => (a && b ? EXP[LOG[a] + LOG[b]] : 0);
const div = (a, b) => (a ? EXP[(LOG[a] + 255 - LOG[b]) % 255] : 0);
const pow = (a, n) => EXP[(((LOG[a] * n) % 255) + 255) % 255];
const inv = (a) => EXP[255 - LOG[a]];
const polyScale = (p, s) => p.map((c) => mul(c, s));
function polyAdd(p, q) {
  const r = new Array(Math.max(p.length, q.length)).fill(0);
  for (let i = 0; i < p.length; i++) r[i + r.length - p.length] = p[i];
  for (let i = 0; i < q.length; i++) r[i + r.length - q.length] ^= q[i];
  return r;
}
function polyMul(p, q) {
  const r = new Array(p.length + q.length - 1).fill(0);
  for (let j = 0; j < q.length; j++) for (let i = 0; i < p.length; i++) r[i + j] ^= mul(p[i], q[j]);
  return r;
}
function polyEval(p, x) {
  let y = p[0];
  for (let i = 1; i < p.length; i++) y = mul(y, x) ^ p[i];
  return y;
}

export function rsEncode(data, nsym) {
  let gen = [1];
  for (let i = 0; i < nsym; i++) gen = polyMul(gen, [1, pow(2, i)]);
  const out = new Array(data.length + nsym).fill(0);
  for (let i = 0; i < data.length; i++) out[i] = data[i];
  for (let i = 0; i < data.length; i++) {
    const coef = out[i];
    if (coef) for (let j = 1; j < gen.length; j++) out[i + j] ^= mul(gen[j], coef);
  }
  for (let i = 0; i < data.length; i++) out[i] = data[i];
  return Uint8Array.from(out);
}

/** Corrects up to nsym/2 byte errors in place of a copy; returns the data bytes, or null. */
export function rsDecode(codeword, nsym) {
  const msg = Array.from(codeword);
  const synd = [0];
  for (let i = 0; i < nsym; i++) synd.push(polyEval(msg, pow(2, i)));
  if (synd.every((s) => s === 0)) return Uint8Array.from(msg.slice(0, msg.length - nsym));

  // Berlekamp–Massey: error locator polynomial.
  let errLoc = [1];
  let oldLoc = [1];
  for (let i = 0; i < nsym; i++) {
    const k = i + 1;
    let delta = synd[k];
    for (let j = 1; j < errLoc.length; j++) delta ^= mul(errLoc[errLoc.length - 1 - j], synd[k - j]);
    oldLoc = [...oldLoc, 0];
    if (delta !== 0) {
      if (oldLoc.length > errLoc.length) {
        const newLoc = polyScale(oldLoc, delta);
        oldLoc = polyScale(errLoc, inv(delta));
        errLoc = newLoc;
      }
      errLoc = polyAdd(errLoc, polyScale(oldLoc, delta));
    }
  }
  while (errLoc.length && errLoc[0] === 0) errLoc.shift();
  const errs = errLoc.length - 1;
  if (errs * 2 > nsym) return null;

  // Chien search: error positions.
  const rev = [...errLoc].reverse();
  const errPos = [];
  for (let i = 0; i < msg.length; i++) if (polyEval(rev, pow(2, i)) === 0) errPos.push(msg.length - 1 - i);
  if (errPos.length !== errs) return null;

  // Forney: error magnitudes.
  const coefPos = errPos.map((p) => msg.length - 1 - p);
  let locator = [1];
  for (const i of coefPos) locator = polyMul(locator, polyAdd([1], [pow(2, i), 0]));
  const product = polyMul([...synd].reverse(), locator);
  const evaluator = product.slice(product.length - locator.length).reverse();
  const X = coefPos.map((c) => pow(2, c));
  for (let i = 0; i < X.length; i++) {
    const xiInv = inv(X[i]);
    let prime = 1;
    for (let j = 0; j < X.length; j++) if (j !== i) prime = mul(prime, 1 ^ mul(xiInv, X[j]));
    if (prime === 0) return null;
    const y = mul(X[i], polyEval([...evaluator].reverse(), xiInv));
    msg[errPos[i]] ^= div(y, prime);
  }
  for (let i = 0; i < nsym; i++) if (polyEval(msg, pow(2, i)) !== 0) return null;
  return Uint8Array.from(msg.slice(0, msg.length - nsym));
}

// ---------- Encode ----------

/**
 * Returns the cells to draw: `dark` for every data cell (true = dark dot), plus the marker centres.
 * Draw: dark cells as squares of half-side 0.26–0.32 (or dots of radius 0.3–0.4), pale cells as small light dots (or nothing),
 * markers as a ring (3.5/2.5) around a dot (1.5), all on a light background.
 */
export function encode(login) {
  const payload = packPayload(login);
  const { cells, count, totalBytes, ecBytes, stride, whiten } = layout();
  const codeword = rsEncode(payload, ecBytes);
  const dark = new Uint8Array(count);
  for (let k = 0; k < count; k++) {
    const bit = k < totalBytes * 8 ? (codeword[k >> 3] >> (7 - (k & 7))) & 1 : 0;
    dark[(k * stride) % count] = bit ^ whiten[k];
  }
  return { cells: cells.map(([x, y], i) => ({ x, y, dark: dark[i] === 1 })), markers: BULLSEYES, anchors: ANCHORS, radius: RADIUS };
}

// ---------- Read ----------

/** Reads the cells' bits (as sampled, dark = 1) back into the login, or null. */
export function decodeBits(darkByCell) {
  const { count, totalBytes, ecBytes, stride, whiten } = layout();
  const codeword = new Uint8Array(totalBytes);
  for (let k = 0; k < totalBytes * 8; k++) {
    const bit = darkByCell[(k * stride) % count] ^ whiten[k];
    if (bit) codeword[k >> 3] |= 1 << (7 - (k & 7));
  }
  const data = rsDecode(codeword, ecBytes);
  return data ? unpackPayload(data) : null;
}

/**
 * Finds and reads a Dot Code in a greyscale image (one byte per pixel, row by row).
 * Returns { id, token, code } or null.
 */
export function readImage(gray, width, height) {
  const dark = binarize(gray, width, height);
  const centres = findMarkers(dark, width, height).slice(0, 6);
  if (centres.length < 2) return null;
  const blobs = findBlobs(dark, width, height);
  for (const [p, q] of combinations(centres, 2)) {
    // Either bullseye may be the top-left one.
    for (const [tl, br] of [
      [p, q],
      [q, p],
    ]) {
      const [tr, bl] = findAnchors(blobs, tl, br);
      for (const a of tr) {
        for (const b of bl) {
          const h = homography(MARKERS, [[tl.x, tl.y], a, [br.x, br.y], b]);
          if (!h) continue;
          const bits = sampleCells(h, dark, width, height);
          if (!bits) continue;
          const login = decodeBits(bits);
          if (login) return login;
        }
      }
    }
  }
  return null;
}

/** Adaptive threshold (Bradley): a pixel is dark when it is 15% below the mean of its neighbourhood. */
export function binarize(gray, width, height) {
  const integral = new Float64Array((width + 1) * (height + 1));
  for (let y = 0; y < height; y++) {
    let row = 0;
    for (let x = 0; x < width; x++) {
      row += gray[y * width + x];
      integral[(y + 1) * (width + 1) + x + 1] = integral[y * (width + 1) + x + 1] + row;
    }
  }
  const half = Math.max(8, Math.floor(Math.max(width, height) / 16));
  const out = new Uint8Array(width * height);
  for (let y = 0; y < height; y++) {
    const y0 = Math.max(0, y - half);
    const y1 = Math.min(height, y + half + 1);
    for (let x = 0; x < width; x++) {
      const x0 = Math.max(0, x - half);
      const x1 = Math.min(width, x + half + 1);
      const sum = integral[y1 * (width + 1) + x1] - integral[y0 * (width + 1) + x1] - integral[y1 * (width + 1) + x0] + integral[y0 * (width + 1) + x0];
      const mean = sum / ((x1 - x0) * (y1 - y0));
      out[y * width + x] = gray[y * width + x] * 100 < mean * 85 ? 1 : 0;
    }
  }
  return out;
}

function ratioOk(runs) {
  const total = runs[0] + runs[1] + runs[2] + runs[3] + runs[4];
  if (total < 7) return false;
  const u = total / 7;
  const tol = u * 0.7;
  return (
    Math.abs(runs[0] - u) < tol &&
    Math.abs(runs[1] - u) < tol &&
    Math.abs(runs[2] - 3 * u) < tol * 2 &&
    Math.abs(runs[3] - u) < tol &&
    Math.abs(runs[4] - u) < tol
  );
}

/** Walks from (x, y) in direction (dx, dy) both ways; returns [centre offset, total] if 1:1:3:1:1 holds. */
function crossCheck(dark, width, height, x, y, dx, dy, maxTotal) {
  const at = (i) => {
    const px = Math.round(x + dx * i);
    const py = Math.round(y + dy * i);
    return px >= 0 && py >= 0 && px < width && py < height ? dark[py * width + px] : -1;
  };
  if (at(0) !== 1) return null;
  const runs = [0, 0, 0, 0, 0];
  let i = 0;
  while (at(i) === 1 && i < maxTotal) {
    runs[2]++;
    i++;
  }
  const centreEnd = i;
  for (const [slot, colour] of [
    [3, 0],
    [4, 1],
  ]) {
    while (at(i) === colour && i < maxTotal) {
      runs[slot]++;
      i++;
    }
  }
  i = -1;
  while (at(i) === 1 && -i < maxTotal) {
    runs[2]++;
    i--;
  }
  const centreStart = i + 1;
  for (const [slot, colour] of [
    [1, 0],
    [0, 1],
  ]) {
    while (at(i) === colour && -i < maxTotal) {
      runs[slot]++;
      i--;
    }
  }
  if (runs.some((r) => r === 0) || !ratioOk(runs)) return null;
  return { offset: (centreStart + centreEnd - 1) / 2, total: runs.reduce((a, b) => a + b, 0) };
}

/** Bullseye markers, strongest first: centres where rows, columns and both diagonals read 1:1:3:1:1. */
export function findMarkers(dark, width, height) {
  const hits = [];
  for (let y = 0; y < height; y++) {
    const runs = [];
    let colour = dark[y * width];
    let length = 0;
    for (let x = 0; x <= width; x++) {
      const c = x < width ? dark[y * width + x] : -1;
      if (c === colour) {
        length++;
        continue;
      }
      runs.push(length);
      if (runs.length > 5) runs.shift();
      if (colour === 1 && runs.length === 5 && ratioOk(runs)) {
        const total = runs.reduce((a, b) => a + b, 0);
        let cx = x - runs[4] - runs[3] - runs[2] / 2;
        const v = crossCheck(dark, width, height, Math.round(cx), y, 0, 1, total * 2);
        if (v && Math.abs(v.total - total) < total * 0.5) {
          const cy = y + v.offset;
          const h = crossCheck(dark, width, height, Math.round(cx), Math.round(cy), 1, 0, total * 2);
          if (h) {
            cx = Math.round(cx) + h.offset;
            const d1 = crossCheck(dark, width, height, Math.round(cx), Math.round(cy), 1, 1, total * 2);
            const d2 = crossCheck(dark, width, height, Math.round(cx), Math.round(cy), 1, -1, total * 2);
            if (d1 && d2) hits.push({ x: cx, y: cy, size: (h.total + v.total) / 2 });
          }
        }
      }
      colour = c;
      length = 1;
    }
  }
  const clusters = [];
  for (const hit of hits) {
    const near = clusters.find((c) => Math.hypot(c.x - hit.x, c.y - hit.y) < c.size * 0.3);
    if (near) {
      near.x = (near.x * near.n + hit.x) / (near.n + 1);
      near.y = (near.y * near.n + hit.y) / (near.n + 1);
      near.size = (near.size * near.n + hit.size) / (near.n + 1);
      near.n++;
    } else {
      clusters.push({ ...hit, n: 1 });
    }
  }
  return clusters.sort((a, b) => b.n - a.n);
}

/**
 * Solid dark blobs that could be anchors: every 4-connected dark region, with its centre, area and
 * bounding box. Small ones (data dots) are dropped later by size.
 */
export function findBlobs(dark, width, height) {
  const label = new Uint8Array(width * height);
  const blobs = [];
  const stack = [];
  for (let start = 0; start < width * height; start++) {
    if (!dark[start] || label[start]) continue;
    label[start] = 1;
    stack.push(start);
    let area = 0;
    let sx = 0;
    let sy = 0;
    let minX = width;
    let maxX = 0;
    let minY = height;
    let maxY = 0;
    while (stack.length) {
      const i = stack.pop();
      const x = i % width;
      const y = (i - x) / width;
      area++;
      sx += x;
      sy += y;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      if (x + 1 < width && dark[i + 1] && !label[i + 1]) (label[i + 1] = 1), stack.push(i + 1);
      if (x > 0 && dark[i - 1] && !label[i - 1]) (label[i - 1] = 1), stack.push(i - 1);
      if (y + 1 < height && dark[i + width] && !label[i + width]) (label[i + width] = 1), stack.push(i + width);
      if (y > 0 && dark[i - width] && !label[i - width]) (label[i - width] = 1), stack.push(i - width);
    }
    if (area < 12) continue;
    const bw = maxX - minX + 1;
    const bh = maxY - minY + 1;
    if (bw > bh * 2.5 || bh > bw * 2.5 || area < bw * bh * 0.4) continue;
    blobs.push({ x: sx / area, y: sy / area, area });
  }
  return blobs;
}

/**
 * Anchor candidates for the bullseyes taken as top left and bottom right: blobs of about an anchor's
 * size, top right ones on one side of the line between the bullseyes and bottom left ones on the
 * other, nearest first to where the bullseyes predict them (rotation and scale only). Up to 4 each:
 * [[[x, y], …], [[x, y], …]].
 */
export function findAnchors(blobs, tl, br) {
  const dx = br.x - tl.x;
  const dy = br.y - tl.y;
  const span = 2 * MARKER; // code-plane offset from tl to br is (span, span)
  const sr = (dx + dy) / (2 * span);
  const si = (dy - dx) / (2 * span);
  const unit = Math.hypot(sr, si);
  if (unit < 1) return [[], []];
  const expected = (2 * ANCHOR_HALF * unit) ** 2;
  const fits = blobs.filter(
    (b) =>
      b.area > expected * 0.2 &&
      b.area < expected * 3 &&
      Math.hypot(b.x - tl.x, b.y - tl.y) > 4 * unit &&
      Math.hypot(b.x - br.x, b.y - br.y) > 4 * unit &&
      Math.hypot(b.x - (tl.x + br.x) / 2, b.y - (tl.y + br.y) / 2) > 6 * unit,
  );
  return ANCHORS.map(([ax, ay], k) => {
    const ox = ax + MARKER;
    const oy = ay + MARKER;
    const px = tl.x + sr * ox - si * oy;
    const py = tl.y + si * ox + sr * oy;
    // Top right lies where the cross product with tl→br is negative (y down), bottom left positive.
    return fits
      .filter((b) => (dx * (b.y - tl.y) - dy * (b.x - tl.x)) * (k === 0 ? -1 : 1) > 0)
      .map((b) => ({ c: [b.x, b.y], d: Math.hypot(b.x - px, b.y - py) }))
      .sort((a, b) => a.d - b.d)
      .slice(0, 4)
      .map((b) => b.c);
  });
}

function* combinations(list, k, start = 0, picked = []) {
  if (picked.length === k) {
    yield picked;
    return;
  }
  for (let i = start; i < list.length; i++) yield* combinations(list, k, i + 1, [...picked, list[i]]);
}

/** Maps grid points to image points: solves the 8 unknowns of a perspective transform. */
export function homography(from, to) {
  const a = [];
  const b = [];
  for (let i = 0; i < 4; i++) {
    const [x, y] = from[i];
    const [u, v] = to[i];
    a.push([x, y, 1, 0, 0, 0, -u * x, -u * y]);
    b.push(u);
    a.push([0, 0, 0, x, y, 1, -v * x, -v * y]);
    b.push(v);
  }
  for (let col = 0; col < 8; col++) {
    let pivot = col;
    for (let r = col + 1; r < 8; r++) if (Math.abs(a[r][col]) > Math.abs(a[pivot][col])) pivot = r;
    if (Math.abs(a[pivot][col]) < 1e-9) return null;
    [a[col], a[pivot]] = [a[pivot], a[col]];
    [b[col], b[pivot]] = [b[pivot], b[col]];
    for (let r = 0; r < 8; r++) {
      if (r === col) continue;
      const f = a[r][col] / a[col][col];
      for (let c = col; c < 8; c++) a[r][c] -= f * a[col][c];
      b[r] -= f * b[col];
    }
  }
  const h = b.map((v, i) => v / a[i][i]);
  return (x, y) => {
    const w = h[6] * x + h[7] * y + 1;
    return [(h[0] * x + h[1] * y + h[2]) / w, (h[3] * x + h[4] * y + h[5]) / w];
  };
}

/** Samples every data cell: dark when most of 5 points around its centre are dark. */
function sampleCells(map, dark, width, height) {
  const { cells } = layout();
  const out = new Uint8Array(cells.length);
  const offsets = [
    [0, 0],
    [0.15, 0],
    [-0.15, 0],
    [0, 0.15],
    [0, -0.15],
  ];
  for (let i = 0; i < cells.length; i++) {
    const [gx, gy] = cells[i];
    let votes = 0;
    for (const [ox, oy] of offsets) {
      const [x, y] = map(gx + ox, gy + oy);
      const px = Math.round(x);
      const py = Math.round(y);
      if (px < 0 || py < 0 || px >= width || py >= height) return null;
      votes += dark[py * width + px];
    }
    out[i] = votes >= 3 ? 1 : 0;
  }
  return out;
}
