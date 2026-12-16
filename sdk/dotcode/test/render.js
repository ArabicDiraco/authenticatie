// A camera-like picture of a Dot Code, for the readers' tests (JS here, Swift in the app).
import { ANCHORS, ANCHOR_HALF, BULLSEYES, MARKER_DOT, MARKER_INNER, MARKER_OUTER, RADIUS, encode } from '../authentic-dotcode.js';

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
