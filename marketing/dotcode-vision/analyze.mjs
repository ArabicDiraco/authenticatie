// Runs the Dot Code reader step by step on the test photos and saves what it sees at each step,
// for the "what the computer sees" video. Uses the reader's own functions (sdk/dotcode).
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { deflateSync } from 'node:zlib';
import {
  binarize, findMarkers, findBlobs, findAnchors, homography, layout, encode, rsDecode, unpackPayload, MARKERS,
} from '../../sdk/dotcode/authentic-dotcode.js';

const VEC = new URL('../../AuthenticatieTests/DotCodeVectors/', import.meta.url);
const vectors = JSON.parse(readFileSync(new URL('vectors.json', VEC), 'utf8'));
mkdirSync('data', { recursive: true });

// Minimal greyscale PNG writer.
function png(gray, w, h) {
  const raw = Buffer.alloc((w + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w + 1)] = 0; Buffer.from(gray.buffer, gray.byteOffset + y * w, w).copy(raw, y * (w + 1) + 1); }
  const crcTable = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
  const crc = (b) => { let c = 0xffffffff; for (const x of b) c = crcTable[(c ^ x) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (type, data) => { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const td = Buffer.concat([Buffer.from(type), data]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([len, td, c]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 0;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

function* pairs(list) { for (let i = 0; i < list.length; i++) for (let j = i + 1; j < list.length; j++) yield [list[i], list[j]]; }

const { cells, count, totalBytes, ecBytes, stride, whiten } = layout();
const OFFS = [[0, 0], [0.15, 0], [-0.15, 0], [0, 0.15], [0, -0.15]];
const out = [];
for (const name of ['glare', 'upside-down-tilted', 'smudge-rotated']) {
  const meta = vectors.photos.find((p) => p.name === name);
  const buf = readFileSync(new URL(meta.file, VEC));
  const w = buf.readUInt32LE(0), h = buf.readUInt32LE(4);
  const gray = Uint8Array.from(buf.subarray(8));
  const t0 = performance.now();
  const dark = binarize(gray, w, h);
  const markers = findMarkers(dark, w, h);
  const blobs = findBlobs(dark, w, h);
  let found = null, tries = 0;
  outer: for (const [p, q] of pairs(markers.slice(0, 6))) {
    for (const [tl, br] of [[p, q], [q, p]]) {
      const [tr, bl] = findAnchors(blobs, tl, br);
      for (const a of tr) for (const b of bl) {
        tries++;
        const map = homography(MARKERS, [[tl.x, tl.y], a, [br.x, br.y], b]);
        if (!map) continue;
        const pts = [], bits = new Uint8Array(count);
        let ok = true;
        for (let i = 0; i < count; i++) {
          let votes = 0;
          for (const [ox, oy] of OFFS) {
            const [x, y] = map(cells[i][0] + ox, cells[i][1] + oy);
            const px = Math.round(x), py = Math.round(y);
            if (px < 0 || py < 0 || px >= w || py >= h) { ok = false; break; }
            votes += dark[py * w + px];
          }
          if (!ok) break;
          bits[i] = votes >= 3 ? 1 : 0;
          pts.push(map(cells[i][0], cells[i][1]).map((v) => +v.toFixed(2)));
        }
        if (!ok) continue;
        const codeword = new Uint8Array(totalBytes);
        for (let k = 0; k < totalBytes * 8; k++) if (bits[(k * stride) % count] ^ whiten[k]) codeword[k >> 3] |= 1 << (7 - (k & 7));
        const data = rsDecode(codeword, ecBytes);
        if (!data) continue;
        const login = unpackPayload(data);
        if (!login) continue;
        found = { tl, br, tr: a, bl: b, map, pts, bits, codeword, data, login, tcandidates: [tr.length, bl.length] };
        break outer;
      }
    }
  }
  const ms = performance.now() - t0;
  if (!found) throw new Error(`no read: ${name}`);
  // Ground truth from the encoder, to show which cells the camera got wrong.
  const truth = Uint8Array.from(encode({ id: meta.id, token: meta.token, code: meta.code }).cells, (c) => (c.dark ? 1 : 0));
  const errCells = [...found.bits].map((b, i) => (b !== truth[i] ? i : -1)).filter((i) => i >= 0);
  // Corrected codeword: re-encode the fixed data by comparing to the truth codeword.
  const goodCodeword = new Uint8Array(totalBytes);
  for (let k = 0; k < totalBytes * 8; k++) if (truth[(k * stride) % count] ^ whiten[k]) goodCodeword[k >> 3] |= 1 << (7 - (k & 7));
  const badBytes = [...found.codeword].map((b, i) => (b !== goodCodeword[i] ? i : -1)).filter((i) => i >= 0);
  // A scan row through the top-left bullseye, with its runs, to show the 1:1:3:1:1 test.
  const ry = Math.round(found.tl.y);
  const row = Array.from(dark.subarray(ry * w, ry * w + w));
  // Grid lines of the code plane, mapped into the image.
  const grid = [];
  for (let g = -18; g <= 18; g += 3) {
    grid.push(Array.from({ length: 25 }, (_, i) => found.map(g, -18 + i * 1.5).map((v) => +v.toFixed(1))));
    grid.push(Array.from({ length: 25 }, (_, i) => found.map(-18 + i * 1.5, g).map((v) => +v.toFixed(1))));
  }
  let angle = (Math.atan2(found.br.y - found.tl.y, found.br.x - found.tl.x) * 180) / Math.PI - 45;
  angle = ((angle + 540) % 360) - 180;
  const unit = Math.hypot(found.br.x - found.tl.x, found.br.y - found.tl.y) / (24 * Math.SQRT2);
  const linkHash = createHash('sha256').update(`${found.login.id}:${found.login.token}:${found.login.code}`).digest('base64url').slice(0, 16);
  writeFileSync(`data/${name}-gray.png`, png(gray, w, h));
  writeFileSync(`data/${name}-dark.png`, png(Uint8Array.from(dark, (d) => (d ? 0 : 255)), w, h));
  const bins = new Array(64).fill(0);
  for (const v of gray) bins[v >> 2]++;
  const darkShare = dark.reduce((s, v) => s + v, 0) / (w * h);
  out.push({
    name, w, h, hist: { bins, max: Math.max(...bins), dark: +darkShare.toFixed(4) }, ms: +ms.toFixed(1), tries,
    markers: markers.map((m) => ({ x: +m.x.toFixed(1), y: +m.y.toFixed(1), size: +m.size.toFixed(1), n: m.n })),
    blobCount: blobs.length,
    blobs: blobs.filter((b) => b.area >= 6).map((b) => [+b.x.toFixed(1), +b.y.toFixed(1), b.area]),
    tl: [found.tl.x, found.tl.y], br: [found.br.x, found.br.y], tr: found.tr, bl: found.bl,
    candidates: found.tcandidates,
    pts: found.pts, bits: [...found.bits].join(''), errCells, badBytes,
    codeword: Buffer.from(found.codeword).toString('hex'), corrected: Buffer.from(goodCodeword).toString('hex'),
    payload: Buffer.from(found.data).toString('hex'),
    login: found.login, link: `https://id.authic.org/${linkHash}/${found.login.id}/${found.login.token}/${found.login.code}`,
    row: { y: ry, bits: row.join('') }, grid, angle: +angle.toFixed(1), unit: +unit.toFixed(2),
  });
  console.log(name, `${ms.toFixed(1)} ms`, 'markers', markers.length, 'blobs', blobs.length, 'tries', tries, 'cell errors', errCells.length, 'byte errors', badBytes.length, 'angle', angle.toFixed(1), found.login.code);
}
writeFileSync('data/analysis.js', 'window.ANALYSIS=' + JSON.stringify(out) + ';');
