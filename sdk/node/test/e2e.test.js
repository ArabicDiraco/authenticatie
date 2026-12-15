// End-to-end against a running AUTHENTIC API (Development: e-mail codes go to the server log).
// AUTHENTIC_E2E_BASE=http://localhost:5080 AUTHENTIC_E2E_LOG=/path/to/server.log node --test test/*.test.js
// This test plays the AUTHENTIC iPhone app itself: e-mail sign-in, device key, claim, approve.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { generateKeyPairSync, sign, randomUUID } from 'node:crypto';
import { AuthenticLogin, AuthenticError } from '../authentic-login.js';

const base = process.env.AUTHENTIC_E2E_BASE;
const log = process.env.AUTHENTIC_E2E_LOG;
const skip = !base || !log ? 'set AUTHENTIC_E2E_BASE and AUTHENTIC_E2E_LOG' : false;

const json = async (method, path, body, bearer) => {
  const r = await fetch(base + path, { method, headers: { 'content-type': 'application/json', ...(bearer ? { authorization: `Bearer ${bearer}` } : {}) },
    body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, body: await r.json().catch(() => null) };
};

async function signedInApp() {
  const email = `e2e-${randomUUID().slice(0, 8)}@example.com`;
  assert.equal((await json('POST', '/v1/auth/email/start', { email })).status, 202);
  await new Promise(r => setTimeout(r, 300));
  const code = [...readFileSync(log, 'utf8').matchAll(new RegExp(`To: ${email.replace('.', '\\.')} \\| Subject: (\\d{6})`, 'g'))].pop()?.[1];
  assert.ok(code, 'code in server log');
  const tokens = await json('POST', '/v1/auth/email/verify', { email, code });
  assert.equal(tokens.status, 200);
  const bearer = tokens.body.accessToken;
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const jwk = publicKey.export({ format: 'jwk' });
  const raw = Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64');
  const sig = text => sign('sha256', Buffer.from(text), { key: privateKey, dsaEncoding: 'der' }).toString('base64');
  const key = await json('POST', '/v1/device-keys', { publicKey: raw, name: 'E2E iPhone', signature: sig(`AUTHENTIC-DEVICE-KEY-v1\n${raw}`) }, bearer);
  assert.equal(key.status, 201);
  return { email, bearer, keyId: key.body.id, sig };
}

const payloadOf = (d, decision) => ['AUTHENTIC-APPROVAL-v1', `id=${d.id}`, `client=${d.clientId}`, `code=${d.code}`,
  `challenge=${d.challenge}`, `transaction=${d.transaction ? `${d.transaction.amount} ${d.transaction.currency} to ${d.transaction.recipient}` : 'none'}`,
  `decision=${decision}`].join('\n');

const parts = link => { const [hash, id, token, code] = new URL(link).pathname.split('/').filter(Boolean); return { hash, id, token, code }; };

test('QR login: create, approve in the app, verify on the server', { skip }, async () => {
  const sdk = new AuthenticLogin({ clientId: 'diraco-dev', clientSecret: 'dev-only-diraco-secret', baseUrl: base });
  const created = await sdk.createLoginRequest({ channel: 'qr', requester: { ip: '198.51.100.7', userAgent: 'Safari on macOS' } });
  assert.match(created.link, /^https:\/\/id\.authic\.org\/[A-Za-z0-9_-]{16}\/[0-9a-f-]{36}\/[A-Za-z0-9_-]+\/[A-Z0-9]{6}$/);
  assert.ok(created.qrSvg.startsWith('<svg') || created.qrSvg.startsWith('<?xml'));
  assert.equal((await sdk.getLoginRequest(created.id)).status, 'pending');

  const app = await signedInApp();
  const { id, token } = parts(created.link);
  const claim = await json('POST', `/v1/login-requests/${id}/claim`, { token }, app.bearer);
  assert.equal(claim.status, 200);
  assert.equal(claim.body.clientName, 'Arabic Diraco (development)');
  const approve = await json('POST', `/v1/login-requests/${id}/approve`, { deviceKeyId: app.keyId, signature: app.sig(payloadOf(claim.body, 'approve')) }, app.bearer);
  assert.equal(approve.status, 200);

  const state = await sdk.waitForDecision(created.id, { intervalMs: 200 });
  const user = sdk.verifyApproval(state, { id: created.id });
  assert.equal(user.channel, 'qr');
  assert.equal(user.email, app.email);
  assert.equal(user.subject.length, 32);
});

test('Diro app button: payment approval is bound to the exact amount', { skip }, async () => {
  const sdk = new AuthenticLogin({ clientId: 'diraco-dev', clientSecret: 'dev-only-diraco-secret', baseUrl: base });
  const transaction = { amount: 125.5, currency: 'EUR', recipient: 'NL91 ABNA 0417 1643 00 · J. Jansen' };
  const created = await sdk.createLoginRequest({ channel: 'app', returnUrl: 'diro://authentic/return', transaction });
  assert.ok(created.appLink.startsWith('authentic://login/'));
  const app = await signedInApp();
  const { id, token } = parts(created.link);
  const claim = await json('POST', `/v1/login-requests/${id}/claim`, { token }, app.bearer);
  assert.equal(claim.body.transaction.amount, '125.50');
  await json('POST', `/v1/login-requests/${id}/approve`, { deviceKeyId: app.keyId, signature: app.sig(payloadOf(claim.body, 'approve')) }, app.bearer);
  const state = await sdk.getLoginRequest(created.id);
  assert.equal(sdk.verifyApproval(state, { id: created.id, transaction }).channel, 'app');
  assert.throws(() => sdk.verifyApproval(state, { id: created.id, transaction: { ...transaction, amount: 1250 } }), AuthenticError);
});

test('wrong client secret is refused', { skip }, async () => {
  const bad = new AuthenticLogin({ clientId: 'diraco-dev', clientSecret: 'wrong', baseUrl: base });
  await assert.rejects(bad.createLoginRequest(), e => e.status === 401);
});
