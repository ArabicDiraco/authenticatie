// Development only. Films the real DIRACO sign-in page (ArabicDiraco.auth on :4200, AUTHENTIC_DOT_CODE=true)
// while a demo AUTHENTIC account reads the Dot Code from the page canvas, claims and approves the request
// through the AUTHENTIC Development API. Never point it at production.
//   AUTHENTIC_LOG=<api log> NODE_PATH=$(npm root -g) node record-site.mjs
import { createRequire } from 'node:module';
import { mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import { generateKeyPairSync, sign } from 'node:crypto';
import { readImage } from '../../sdk/dotcode/authentic-dotcode.js';
const { chromium } = createRequire(import.meta.url)('playwright');

const API = process.env.AUTHENTIC_BASE || 'http://127.0.0.1:5080', LOG = process.env.AUTHENTIC_LOG;
const EMAIL = 'sara.demo@example.com';
const OUT = process.env.OUT || 'site-frames';
mkdirSync(OUT, { recursive: true });
const call = async (method, path, body, bearer) => {
  const r = await fetch(API + path, { method, headers: { 'content-type': 'application/json', ...(bearer ? { authorization: `Bearer ${bearer}` } : {}) }, body: body ? JSON.stringify(body) : undefined });
  const j = await r.json().catch(() => null);
  if (!r.ok) throw new Error(`${method} ${path}: ${r.status} ${JSON.stringify(j)}`);
  return j;
};

// The "phone": signed in to AUTHENTIC with a device key, before the recording starts.
await call('POST', '/v1/auth/email/start', { email: EMAIL });
let code;
for (let i = 0; i < 40 && !code; i++) {
  await new Promise((r) => setTimeout(r, 250));
  code = [...readFileSync(LOG, 'utf8').matchAll(new RegExp(`To: ${EMAIL.replace(/[.+]/g, '\\$&')} \\| Subject: (\\d{6})`, 'g'))].pop()?.[1];
}
const { accessToken: bearer } = await call('POST', '/v1/auth/email/verify', { email: EMAIL, code });
const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
const jwk = publicKey.export({ format: 'jwk' });
const raw = Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64');
const sig = (t) => sign('sha256', Buffer.from(t), { key: privateKey, dsaEncoding: 'der' }).toString('base64');
const key = await call('POST', '/v1/device-keys', { publicKey: raw, name: 'iPhone', signature: sig(`AUTHENTIC-DEVICE-KEY-v1\n${raw}`) }, bearer);

const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1.5,
  userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36' });
const page = await ctx.newPage();
await page.goto('http://localhost:4200/login', { waitUntil: 'networkidle' });
await page.waitForSelector('canvas.authentic-code');
await page.waitForTimeout(800);

const frames = [], events = {};
const t0 = Date.now();
let state = 'showing', details, link, approveDone = false;
const canvasRect = await page.locator('canvas.authentic-code').boundingBox();

while (true) {
  const t = (Date.now() - t0) / 1000;
  const file = `f${String(frames.length).padStart(5, '0')}.jpg`;
  await page.screenshot({ path: `${OUT}/${file}`, type: 'jpeg', quality: 92 });
  frames.push({ file, t: (Date.now() - t0) / 1000 });

  if (state === 'showing' && t > 4) {
    // Read the Dot Code from the page's own canvas, as the app's camera would.
    const img = await page.evaluate(() => {
      const c = document.querySelector('canvas.authentic-code');
      const d = c.getContext('2d').getImageData(0, 0, c.width, c.height);
      const g = new Array(c.width * c.height);
      for (let i = 0; i < g.length; i++) {
        const a = d.data[i * 4 + 3] / 255;
        const lum = 0.299 * d.data[i * 4] + 0.587 * d.data[i * 4 + 1] + 0.114 * d.data[i * 4 + 2];
        g[i] = Math.round(lum * a + 255 * (1 - a));
      }
      return { w: c.width, h: c.height, g };
    });
    const login = readImage(Uint8Array.from(img.g), img.w, img.h);
    if (!login) { console.log('no read yet'); continue; }
    events.scanned = t;
    link = login;
    details = await call('POST', `/v1/login-requests/${login.id}/claim`, { token: login.token }, bearer);
    events.claimed = (Date.now() - t0) / 1000;
    state = 'claimed';
    console.log('read', login.code, '->', details.clientName, details.displayCode, details.requesterUserAgent);
  }
  if (state === 'claimed' && t > 15 && !approveDone) {
    const payload = ['AUTHENTIC-APPROVAL-v1', `id=${details.id}`, `client=${details.clientId}`, `code=${details.code}`,
      `challenge=${details.challenge}`, 'transaction=none', 'decision=approve'].join('\n');
    const r = await call('POST', `/v1/login-requests/${details.id}/approve`, { deviceKeyId: key.id, signature: sig(payload) }, bearer);
    approveDone = true;
    events.approved = (Date.now() - t0) / 1000;
    events.approvedStatus = r.status;
    state = 'approved';
  }
  if (state === 'approved' && !events.signedIn && !page.url().includes('/login')) {
    events.signedIn = t;
    events.signedInUrl = page.url();
  }
  if (events.signedIn && t > events.signedIn + 6) break;
  if (t > 45) { console.log('timeout', page.url()); break; }
}
writeFileSync(`${OUT}/timeline.json`, JSON.stringify({ frames, events, details, canvasRect, viewport: { w: 1440, h: 900, dsf: 1.5 } }, null, 1));
console.log(JSON.stringify(events), frames.length, 'frames');
await browser.close();
