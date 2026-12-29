// "Log in with AUTHENTIC": server-side helper for a service (relying party) such as auth.diraco.com.
// Zero dependencies, Node 18+. Keep the client secret on the server: never send it to a browser or app.
import { createPublicKey, verify } from 'node:crypto';

export class AuthenticError extends Error {
  constructor(status, code, detail) {
    super(detail || code || `AUTHENTIC API error ${status}`);
    this.status = status;
    this.code = code;
  }
}

export class AuthenticLogin {
  /**
   * @param {{ clientId: string, clientSecret: string, baseUrl?: string, fetch?: typeof fetch }} options
   */
  constructor({ clientId, clientSecret, baseUrl = 'https://api.authic.org', fetch: f = globalThis.fetch }) {
    if (!clientId || !clientSecret) throw new Error('clientId and clientSecret are required');
    this.clientId = clientId;
    this.baseUrl = baseUrl.replace(/\/+$/, '');
    this.fetch = f;
    this.auth = 'Basic ' + Buffer.from(`${clientId}:${clientSecret}`).toString('base64');
  }

  async #call(method, path, body) {
    const response = await this.fetch(this.baseUrl + path, {
      method,
      headers: { authorization: this.auth, accept: 'application/json', ...(body ? { 'content-type': 'application/json' } : {}) },
      body: body ? JSON.stringify(body) : undefined,
    });
    const json = await response.json().catch(() => null);
    if (!response.ok) throw new AuthenticError(response.status, json?.code, json?.detail);
    return json;
  }

  /**
   * Starts a login (or payment approval). Valid for 2 minutes.
   * channel "qr": show `qrSvg` on a web page; the user scans it with the AUTHENTIC app.
   * channel "app": open `appLink` from your own mobile app (e.g. Diro); AUTHENTIC returns to `returnUrl`.
   * platform: which of your registered platforms the user logs in to (for a sign-in server shared by
   * several apps). AUTHENTIC shows that platform's name; an unregistered one is refused (400).
   * @param {{ channel?: 'qr'|'app', platform?: string, returnUrl?: string,
   *           requester?: { ip?: string, userAgent?: string, location?: string },
   *           transaction?: { amount: number|string, currency: string, recipient: string } }} [options]
   * @returns {Promise<{ id: string, link: string, appLink: string, code: string, displayCode: string, expiresAt: string, qrSvg: string }>}
   */
  createLoginRequest({ channel = 'qr', platform, returnUrl, requester, transaction } = {}) {
    return this.#call('POST', '/v1/login-requests', {
      channel,
      platform,
      returnUrl,
      requester,
      transaction: transaction && { ...transaction, amount: Number(transaction.amount) },
    });
  }

  /**
   * Current state. status: pending | claimed | approved | rejected | expired.
   * channel tells you how the user approved: "qr" (scanned on the web) or "app" (button in your app).
   * A rejected state carries `decidedBy: { subject, decidedAt, signed }`: who declined, with the same
   * pairwise subject an approval gives (`signed` is true when the device signed the decline).
   */
  getLoginRequest(id) {
    if (!/^[0-9a-f-]{36}$/i.test(id)) throw new Error('invalid login request id');
    return this.#call('GET', `/v1/login-requests/${encodeURIComponent(id)}`);
  }

  /**
   * Polls until the request is decided or expired (default every 1.5 s, at most 2.5 minutes).
   * @returns the final state
   */
  async waitForDecision(id, { intervalMs = 1500, timeoutMs = 150_000, signal } = {}) {
    const end = Date.now() + timeoutMs;
    for (;;) {
      const state = await this.getLoginRequest(id);
      if (['approved', 'rejected', 'expired'].includes(state.status) || Date.now() > end) return state;
      if (signal?.aborted) throw signal.reason ?? new Error('aborted');
      await new Promise(r => setTimeout(r, intervalMs));
    }
  }

  /**
   * Flags the account that approved or declined this request, after a security event on your side
   * (for example `wireless_blocked`). While the flag lasts that person can't approve payments for
   * your service; logins keep working. At most (and by default) 30 days; repeating it extends it.
   * The request must be decided: a rejected state names who declined in `decidedBy`.
   * @param {string} id
   * @param {{ reason: string, reference?: string, until?: string|Date }} details
   * @returns {Promise<{ flagged: true, subject: string, expiresAt: string }>}
   */
  reportLoginRequest(id, { reason, reference, until } = {}) {
    if (!/^[0-9a-f-]{36}$/i.test(id)) throw new Error('invalid login request id');
    if (!/^[a-z_]{3,40}$/.test(reason ?? '')) throw new Error('reason must be 3 to 40 of a-z and _');
    return this.#call('POST', `/v1/login-requests/${encodeURIComponent(id)}/report`, {
      reason,
      reference,
      until: until instanceof Date ? until.toISOString() : until,
    });
  }

  /**
   * Lifts your service's flags on the account with this pairwise subject (for example once your
   * fraud desk has released the person). Other services' flags are untouched.
   * @returns {Promise<{ cleared: number }>}
   */
  clearFlags(subject) {
    if (typeof subject !== 'string' || !subject || subject.length > 64) throw new Error('invalid subject');
    return this.#call('POST', '/v1/flags/clear', { subject });
  }

  /**
   * Checks an approved state end to end before you sign the user in:
   * - status is "approved" and the id is the one you created,
   * - the signed text names this request, your client id, "decision=approve" and (for payments)
   *   exactly the amount, currency and recipient you asked for,
   * - the ECDSA P-256 signature over that text verifies with the device's public key.
   * Returns { subject, email, channel, deviceName, approvedAt } or throws.
   * `subject` is the stable user id for YOUR service (pairwise: other services see a different one).
   */
  verifyApproval(state, { id, transaction } = {}) {
    if (state?.status !== 'approved' || !state.result) throw new AuthenticError(400, 'not_approved', 'Not approved');
    if (id && state.id !== id) throw new AuthenticError(400, 'id_mismatch', 'Different login request');
    const r = state.result;
    const lines = Object.fromEntries(r.signedPayload.split('\n').slice(1).map(l => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
    if (!r.signedPayload.startsWith('AUTHENTIC-APPROVAL-v1\n')) throw new AuthenticError(400, 'bad_payload', 'Unknown payload version');
    if (lines.id !== state.id) throw new AuthenticError(400, 'bad_payload', 'Payload is for another request');
    if (lines.client !== this.clientId) throw new AuthenticError(400, 'bad_payload', 'Payload is for another client');
    if (lines.decision !== 'approve') throw new AuthenticError(400, 'bad_payload', 'Not an approval');
    const expected = transaction
      ? `${Number(transaction.amount).toFixed(2)} ${transaction.currency} to ${transaction.recipient}`
      : 'none';
    if (lines.transaction !== expected) throw new AuthenticError(400, 'transaction_mismatch', 'Approved details differ from the request');
    if (!verifySignature(r.devicePublicKey, r.signedPayload, r.signature)) {
      throw new AuthenticError(400, 'invalid_signature', 'Device signature does not verify');
    }
    return { subject: r.subject, email: r.email, channel: r.channel, deviceName: r.deviceName, approvedAt: r.approvedAt };
  }
}

/** ECDSA P-256 / SHA-256, DER signature; public key = base64 of the 65-byte uncompressed point. */
export function verifySignature(publicKeyBase64, payload, signatureBase64) {
  const raw = Buffer.from(publicKeyBase64, 'base64');
  if (raw.length !== 65 || raw[0] !== 0x04) return false;
  const b64url = b => b.toString('base64url');
  try {
    const key = createPublicKey({ format: 'jwk', key: { kty: 'EC', crv: 'P-256', x: b64url(raw.subarray(1, 33)), y: b64url(raw.subarray(33)) } });
    return verify('sha256', Buffer.from(payload, 'utf8'), { key, dsaEncoding: 'der' }, Buffer.from(signatureBase64, 'base64'));
  } catch {
    return false;
  }
}
