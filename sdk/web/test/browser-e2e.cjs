// Browser end-to-end test of the web widget against the demo backend (sdk/node/example/server.js on :5173)
// and a Development AUTHENTIC API on :5080. Needs Playwright and jsQR (Apache-2.0): npm i jsqr@1.4.0
// Run: node sdk/web/test/browser-e2e.cjs <api-log-file> <screenshot-dir>
const { chromium } = require('playwright');
const fs = require('fs');
const crypto = require('crypto');
const base = 'http://127.0.0.1:5080', log = process.argv[2];
const jsqr = fs.readFileSync(require.resolve('jsqr/dist/jsQR.js'), 'utf8');
const json = async (m, p, b, t) => { const r = await fetch(base + p, { method: m, headers: { 'content-type': 'application/json', ...(t ? { authorization: 'Bearer ' + t } : {}) }, body: b ? JSON.stringify(b) : undefined }); return { s: r.status, b: await r.json().catch(() => null) }; };
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 600, height: 760 } });
  await p.goto('http://localhost:5173/');
  await p.click('.authentic-btn');
  await p.waitForSelector('.authentic-qr');
  await p.waitForTimeout(300);
  await p.screenshot({ path: process.argv[3] + '/web-qr.png' });
  const code = await p.textContent('.authentic-code');
  await p.addScriptTag({ content: jsqr });
  const link = await p.evaluate(() => { const img = document.querySelector('.authentic-qr'); const c = document.createElement('canvas'); c.width = 440; c.height = 440; const x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, 440, 440); x.drawImage(img, 20, 20, 400, 400); const d = x.getImageData(0, 0, 440, 440); return jsQR(d.data, 440, 440)?.data; });
  console.log('QR =', link, 'shown code =', code);
  // --- act as the AUTHENTIC app ---
  const email = 'web-e2e-' + Date.now() + '@example.com';
  await json('POST', '/v1/auth/email/start', { email });
  await new Promise(r => setTimeout(r, 300));
  const otp = [...fs.readFileSync(log, 'utf8').matchAll(new RegExp('To: ' + email.replace('.', '\\.') + ' \\| Subject: (\\d{6})', 'g'))].pop()[1];
  const bearer = (await json('POST', '/v1/auth/email/verify', { email, code: otp })).b.accessToken;
  const { privateKey, publicKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const j = publicKey.export({ format: 'jwk' });
  const raw = Buffer.concat([Buffer.from([4]), Buffer.from(j.x, 'base64url'), Buffer.from(j.y, 'base64url')]).toString('base64');
  const sig = t => crypto.sign('sha256', Buffer.from(t), { key: privateKey, dsaEncoding: 'der' }).toString('base64');
  const key = (await json('POST', '/v1/device-keys', { publicKey: raw, name: 'Browser E2E iPhone', signature: sig('AUTHENTIC-DEVICE-KEY-v1\n' + raw) }, bearer)).b;
  const [, id, token, c6] = new URL(link).pathname.split('/').filter(Boolean);
  if (c6.slice(0, 3) + '-' + c6.slice(3) !== code) throw new Error('code on page differs from QR');
  const d = (await json('POST', `/v1/login-requests/${id}/claim`, { token }, bearer)).b;
  await p.waitForSelector('.authentic-claimed', { timeout: 5000 });
  await p.screenshot({ path: process.argv[3] + '/web-claimed.png' });
  const payload = ['AUTHENTIC-APPROVAL-v1', 'id=' + d.id, 'client=' + d.clientId, 'code=' + d.code, 'challenge=' + d.challenge, 'transaction=none', 'decision=approve'].join('\n');
  console.log('approve', (await json('POST', `/v1/login-requests/${id}/approve`, { deviceKeyId: key.id, signature: sig(payload) }, bearer)).s);
  await p.waitForSelector('#who', { timeout: 8000 });
  console.log('PAGE:', await p.textContent('#who'));
  await p.screenshot({ path: process.argv[3] + '/web-done.png' });
  // A second browser that knows the request id can't use it.
  const p2 = await (await b.newContext()).newPage();
  const r2 = await p2.request.get('http://localhost:5173/authentic/status');
  console.log('other browser status:', r2.status(), await r2.text());
  await b.close();
})().catch(e => { console.error(e); process.exit(1); });
