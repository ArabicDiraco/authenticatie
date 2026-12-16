// Development only: plays the AUTHENTIC iPhone app against a Development API, so you can test
// "Log in with AUTHENTIC" end to end without a phone. It signs in with e-mail (the code is read from
// the API log, where Development writes it), adds a P-256 device key, claims the request from the
// link or appLink, and approves (or rejects) it with that key, exactly as the app does.
//
//   AUTHENTIC_BASE=http://127.0.0.1:5080 AUTHENTIC_LOG=/path/to/api.log \
//     node sdk/node/example/dev-iphone.mjs '<link or appLink>' [--reject] [--email you@example.com]
//
// With AUTHENTIC_DEV_STATE=/path/to/file.json the tool stays signed in between runs, as the app does:
// it keeps the session and the device key per e-mail address in that file (development keys only)
// and signs in again only when the session has ended. Without it, every run signs in afresh, which
// the API rate-limits after a few runs with the same address.
//
// Never point this at production: it needs the API log, and production does not write codes there.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { createPrivateKey, generateKeyPairSync, sign, randomUUID } from 'node:crypto';

const base = (process.env.AUTHENTIC_BASE || 'http://127.0.0.1:5080').replace(/\/+$/, '');
const log = process.env.AUTHENTIC_LOG;
const args = process.argv.slice(2);
const link = args.find(a => !a.startsWith('--'));
const decision = args.includes('--reject') ? 'reject' : 'approve';
const emailArg = args.indexOf('--email');
const email = emailArg >= 0 ? args[emailArg + 1] : `dev-${randomUUID().slice(0, 8)}@example.com`;
if (!link || !log) {
  console.error('usage: AUTHENTIC_LOG=<api log> node dev-iphone.mjs <link|appLink> [--reject] [--email e]');
  process.exit(2);
}

const call = async (method, path, body, bearer) => {
  const r = await fetch(base + path, {
    method,
    headers: { 'content-type': 'application/json', ...(bearer ? { authorization: `Bearer ${bearer}` } : {}) },
    body: body ? JSON.stringify(body) : undefined
  });
  const json = await r.json().catch(() => null);
  if (!r.ok) throw new Error(`${method} ${path}: ${r.status} ${JSON.stringify(json)}`);
  return json;
};

const statePath = process.env.AUTHENTIC_DEV_STATE;
const states = statePath && existsSync(statePath) ? JSON.parse(readFileSync(statePath, 'utf8')) : {};
let saved = states[email];
let bearer = saved?.accessToken;
let privateKey = saved ? createPrivateKey(saved.privateKeyPem) : null;
let key = saved ? { id: saved.deviceKeyId } : null;
if (bearer && !(await fetch(base + '/v1/me', { headers: { authorization: `Bearer ${bearer}` } })).ok) bearer = null;

if (!bearer) {
  // 1. Sign in with e-mail; Development writes the code to the log.
  await call('POST', '/v1/auth/email/start', { email });
  let code;
  for (let i = 0; i < 20 && !code; i++) {
    await new Promise(r => setTimeout(r, 250));
    const re = new RegExp(`To: ${email.replace(/[.+]/g, '\\$&')} \\| Subject: (\\d{6})`, 'g');
    code = [...readFileSync(log, 'utf8').matchAll(re)].pop()?.[1];
  }
  if (!code) throw new Error('no sign-in code in the API log (is the API in Development?)');
  ({ accessToken: bearer } = await call('POST', '/v1/auth/email/verify', { email, code }));
  privateKey = null;
}

// 2. Device key (the app keeps this in the Secure Enclave).
const sig = text => sign('sha256', Buffer.from(text), { key: privateKey, dsaEncoding: 'der' }).toString('base64');
if (!privateKey) {
  const pair = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  privateKey = pair.privateKey;
  const jwk = pair.publicKey.export({ format: 'jwk' });
  const raw = Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64');
  key = await call('POST', '/v1/device-keys', { publicKey: raw, name: 'Dev iPhone', signature: sig(`AUTHENTIC-DEVICE-KEY-v1\n${raw}`) }, bearer);
}
if (statePath) {
  states[email] = { accessToken: bearer, deviceKeyId: key.id, privateKeyPem: privateKey.export({ type: 'pkcs8', format: 'pem' }) };
  writeFileSync(statePath, JSON.stringify(states, null, 2), { mode: 0o600 });
}

// 3. Claim with the link's id and token, then sign the decision.
const path = link.startsWith('authentic://') ? link.replace('authentic://login', '') : new URL(link).pathname;
const [, id, token, linkCode] = path.split('/').filter(Boolean);
const d = await call('POST', `/v1/login-requests/${id}/claim`, { token }, bearer);
if (d.code !== linkCode) throw new Error('code in the link does not match the request');
const tx = d.transaction ? `${d.transaction.amount} ${d.transaction.currency} to ${d.transaction.recipient}` : 'none';
const payload = ['AUTHENTIC-APPROVAL-v1', `id=${d.id}`, `client=${d.clientId}`, `code=${d.code}`, `challenge=${d.challenge}`,
  `transaction=${tx}`, `decision=${decision}`].join('\n');
await call('POST', `/v1/login-requests/${id}/${decision}`, { deviceKeyId: key.id, signature: sig(payload) }, bearer);
console.log(JSON.stringify({ decision, id, client: d.clientName, code: d.displayCode ?? d.code, transaction: tx, email }));
