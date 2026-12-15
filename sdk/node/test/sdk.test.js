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
