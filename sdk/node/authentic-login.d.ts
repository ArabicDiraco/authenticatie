export type Channel = 'qr' | 'app';
export interface Transaction { amount: number | string; currency: string; recipient: string }
export interface CreatedLoginRequest { id: string; link: string; appLink: string; code: string; displayCode: string; expiresAt: string; qrSvg: string }
export interface LoginResult { subject: string; email: string | null; approvedAt: string; authenticator: 'AUTHENTIC'; channel: Channel;
  deviceName: string; signedPayload: string; signature: string; devicePublicKey: string }
export interface LoginRequestState { id: string; status: 'pending' | 'claimed' | 'approved' | 'rejected' | 'expired'; channel: Channel; expiresAt: string; result: LoginResult | null }
export interface VerifiedLogin { subject: string; email: string | null; channel: Channel; deviceName: string; approvedAt: string }
export class AuthenticError extends Error { constructor(status: number, code?: string, detail?: string); status: number; code?: string }
export class AuthenticLogin {
  constructor(options: { clientId: string; clientSecret: string; baseUrl?: string; fetch?: typeof fetch });
  createLoginRequest(options?: { channel?: Channel; returnUrl?: string; requester?: { ip?: string; userAgent?: string; location?: string }; transaction?: Transaction }): Promise<CreatedLoginRequest>;
  getLoginRequest(id: string): Promise<LoginRequestState>;
  waitForDecision(id: string, options?: { intervalMs?: number; timeoutMs?: number; signal?: AbortSignal }): Promise<LoginRequestState>;
  verifyApproval(state: LoginRequestState, expected?: { id?: string; transaction?: Transaction }): VerifiedLogin;
}
export function verifySignature(publicKeyBase64: string, payload: string, signatureBase64: string): boolean;
