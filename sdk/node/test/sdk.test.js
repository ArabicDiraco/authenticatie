// Offline tests: signature verification and the approval checks.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign } from 'node:crypto';
import { AuthenticLogin, verifySignature } from '../authentic-login.js';

const sdk = new AuthenticLogin({ clientId: 'diraco-web', clientSecret: 'x', baseUrl: 'http://unused' });
const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
const jwk = publicKey.export({ format: 'jwk' });
const raw = Buffer.concat([Buffer.from([4]), Buffer.from(jwk.x, 'base64url'), Buffer.from(jwk.y, 'base64url')]).toString('base64');
const id = '3f2a8c10-5b7e-4d21-9c3a-0e1f2a3b4c5d';

const approved = (transaction = 'none', { client = 'diraco-web', decision = 'approve' } = {}) => {
  const signedPayload = ['AUTHENTIC-APPROVAL-v1', `id=${id}`, `client=${client}`, 'code=K7Q4M2', 'challenge=abc',
    `transaction=${transaction}`, `decision=${decision}`].join('\n');
  const signature = sign('sha256', Buffer.from(signedPayload), { key: privateKey, dsaEncoding: 'der' }).toString('base64');
  return { id, status: 'approved', channel: 'app', expiresAt: '', result: { subject: 's'.repeat(32), email: 'ana@example.com',
    approvedAt: '', authenticator: 'AUTHENTIC', channel: 'app', deviceName: 'iPhone', signedPayload, signature, devicePublicKey: raw } };
};

test('accepts a genuine approval and reports the channel', () => {
  const v = sdk.verifyApproval(approved(), { id });
  assert.equal(v.channel, 'app');
  assert.equal(v.subject.length, 32);
});

test('payment approval must match amount, currency and recipient exactly', () => {
  const t = { amount: 125.5, currency: 'EUR', recipient: 'J. Jansen' };
  assert.ok(sdk.verifyApproval(approved('125.50 EUR to J. Jansen'), { id, transaction: t }));
  assert.throws(() => sdk.verifyApproval(approved('125.50 EUR to J. Jansen'), { id, transaction: { ...t, amount: 12.55 } }), /differ/);
  assert.throws(() => sdk.verifyApproval(approved('none'), { id, transaction: t }), /differ/);
  assert.throws(() => sdk.verifyApproval(approved('125.50 EUR to J. Jansen'), { id }), /differ/);
});

test('refuses other clients, rejections, other requests and tampered text', () => {
  assert.throws(() => sdk.verifyApproval(approved('none', { client: 'other' }), { id }), /another client/);
  assert.throws(() => sdk.verifyApproval(approved('none', { decision: 'reject' }), { id }), /Not an approval/);
  assert.throws(() => sdk.verifyApproval(approved(), { id: '00000000-0000-0000-0000-000000000000' }), /Different/);
  const s = approved();
  s.result.signedPayload = s.result.signedPayload.replace('K7Q4M2', 'AAAAAA');
  assert.throws(() => sdk.verifyApproval(s, { id }), /signature/);
  assert.throws(() => sdk.verifyApproval({ ...approved(), status: 'pending' }), /Not approved/);
});

test('verifySignature rejects malformed keys and signatures', () => {
  assert.equal(verifySignature('AAAA', 'x', 'AAAA'), false);
  assert.equal(verifySignature(raw, 'x', 'AAAA'), false);
});

test('reportLoginRequest and clearFlags send the service credentials and the right body', async () => {
  const calls = [];
  const fake = async (url, init) => {
    calls.push({ url, init });
    if (url.endsWith('/report')) return new Response(JSON.stringify({ flagged: true, subject: 's'.repeat(32), expiresAt: '2027-01-15T00:00:00Z' }));
    if (url.endsWith('/v1/flags/clear')) return new Response(JSON.stringify({ cleared: 1 }));
    return new Response(JSON.stringify({ code: 'login_request_undecided', detail: 'x' }), { status: 409 });
  };
  const client = new AuthenticLogin({ clientId: 'diraco-pay', clientSecret: 'secret', baseUrl: 'http://api.test/', fetch: fake });
  const flag = await client.reportLoginRequest(id, { reason: 'wireless_blocked', reference: 'FC-20261216-ABCDE', until: new Date('2027-01-15T00:00:00Z') });
  assert.equal(flag.subject, 's'.repeat(32));
  assert.equal(calls[0].url, `http://api.test/v1/login-requests/${id}/report`);
  assert.equal(calls[0].init.method, 'POST');
  assert.equal(calls[0].init.headers.authorization, 'Basic ' + Buffer.from('diraco-pay:secret').toString('base64'));
  assert.deepEqual(JSON.parse(calls[0].init.body), { reason: 'wireless_blocked', reference: 'FC-20261216-ABCDE', until: '2027-01-15T00:00:00.000Z' });
  assert.deepEqual(await client.clearFlags('s'.repeat(32)), { cleared: 1 });
  assert.deepEqual(JSON.parse(calls[1].init.body), { subject: 's'.repeat(32) });

  assert.throws(() => client.reportLoginRequest(id, { reason: 'Not ok' }), /reason/);
  assert.throws(() => client.reportLoginRequest('../x', { reason: 'wireless_blocked' }), /invalid login request id/);
  assert.throws(() => client.clearFlags(''), /invalid subject/);
  const undecided = await (async () => {
    const c = new AuthenticLogin({ clientId: 'a', clientSecret: 'b', baseUrl: 'http://api.test', fetch: async () => new Response('{"code":"login_request_undecided"}', { status: 409 }) });
    return c.reportLoginRequest(id, { reason: 'wireless_blocked' }).catch(e => e);
  })();
  assert.equal(undecided.status, 409);
  assert.equal(undecided.code, 'login_request_undecided');
});

test('createLoginRequest names the platform only when one is given', async () => {
  const bodies = [];
  const client = new AuthenticLogin({ clientId: 'diraco-auth', clientSecret: 'secret', baseUrl: 'http://api.test',
    fetch: async (_url, init) => { bodies.push(JSON.parse(init.body)); return new Response('{}', { status: 201 }); } });
  await client.createLoginRequest({ platform: 'diraco-pay-web' });
  await client.createLoginRequest();
  assert.deepEqual(bodies, [{ channel: 'qr', platform: 'diraco-pay-web' }, { channel: 'qr' }]);
});
