export type Channel = 'qr' | 'app';
export interface Transaction { amount: number | string; currency: string; recipient: string }
export interface CreatedLoginRequest { id: string; link: string; appLink: string; code: string; displayCode: string; expiresAt: string; qrSvg: string }
export interface LoginResult { subject: string; email: string | null; approvedAt: string; authenticator: 'AUTHENTIC'; channel: Channel;
  deviceName: string; signedPayload: string; signature: string; devicePublicKey: string }
export interface DecidedBy { subject: string; decidedAt: string; signed: boolean }
export interface LoginRequestState { id: string; status: 'pending' | 'claimed' | 'approved' | 'rejected' | 'expired'; channel: Channel; expiresAt: string; result: LoginResult | null; decidedBy?: DecidedBy | null }
export interface ReportedFlag { flagged: true; subject: string; expiresAt: string }
export interface VerifiedLogin { subject: string; email: string | null; channel: Channel; deviceName: string; approvedAt: string }
export class AuthenticError extends Error { constructor(status: number, code?: string, detail?: string); status: number; code?: string }
export class AuthenticLogin {
  constructor(options: { clientId: string; clientSecret: string; baseUrl?: string; fetch?: typeof fetch });
  createLoginRequest(options?: { channel?: Channel; platform?: string; returnUrl?: string; requester?: { ip?: string; userAgent?: string; location?: string }; transaction?: Transaction }): Promise<CreatedLoginRequest>;
  getLoginRequest(id: string): Promise<LoginRequestState>;
  waitForDecision(id: string, options?: { intervalMs?: number; timeoutMs?: number; signal?: AbortSignal }): Promise<LoginRequestState>;
  verifyApproval(state: LoginRequestState, expected?: { id?: string; transaction?: Transaction }): VerifiedLogin;
  reportLoginRequest(id: string, details: { reason: string; reference?: string; until?: string | Date }): Promise<ReportedFlag>;
  clearFlags(subject: string): Promise<{ cleared: number }>;
}
export function verifySignature(publicKeyBase64: string, payload: string, signatureBase64: string): boolean;
