# Security report

Updated 2026-12-15. Reference: OWASP MASVS L2 + R (see `docs/OPEN_SOURCE_EVALUATION.md`).

## Controls in place (tested on the backend)

| Control | Where | Evidence |
|---|---|---|
| OTP codes never stored: HMAC with a server pepper | `AuthCrypto` | tests |
| Rate limits per address and per IP; 5 attempts per code; lockout under parallel guessing | `AuthEndpoints` + row locks | `EmailSignInTests` |
| Codes expire (10 min), single use | | tests |
| ES256 access tokens, 10 min; tampered / expired tokens rejected | `TokenService` | tests |
| Refresh rotation, reuse detection revokes the session, parallel refresh: only one wins | | `SessionTests` |
| Revoked session invalidates its access token immediately | JWT `OnTokenValidated` | tests |
| Users can list and revoke only their own sessions; other users' ids answer 404 | `AccountEndpoints` | `AccountSecurityTests` (mutation-checked) |
| Security log only shows the caller's user-facing events | | tests |
| Hash-chained audit log; DB rejects UPDATE/DELETE/TRUNCATE | migration trigger | tests |
| Identity `verified` impossible without all 4 checks passed — in code and in a DB trigger | `VerificationRules`, migration | `IdentityVerificationTests` incl. direct SQL |
| Production refuses to start with the log email sender or without signing key / pepper | `Program.cs`, `AuthKeys` | `ProductionSafetyTests` |
| No known vulnerable NuGet packages | `dotnet list package --vulnerable` | `SBOM.md` |

## Controls in place (iOS, written, not yet compiled or tested on device)

- TOTP secrets and session tokens in the Keychain, `AfterFirstUnlockThisDeviceOnly`, not synced.
- App lock with Face ID / passcode; lock screen hides codes in the app switcher.
- Copied codes are local-only on the pasteboard and expire after 60 s.
- Debug-only sign-in stand-in is compiled out of Release builds; Release talks only to `https://api.authic.org`.
- No third-party SDKs (`SBOM.md`).

## Open risks / not yet done

| Risk | Severity | Plan |
|---|---|---|
| iOS code never compiled or run | High (quality) | Build in Xcode 26, run `AuthenticatieTests` |
| No certificate pinning / App Attest | Medium | App Attest + DeviceCheck before launch |
| Keychain items not bound to biometry (`.biometryCurrentSet`) | Medium | Consider for TOTP secrets |
| Transaction approval: built and tested on the server/SDK; iOS Secure Enclave path untested on a device | Medium | Test on a real iPhone |
| Identity verification has no liveness / authenticity yet | High (cannot verify anyone) | Licensed vendor; status stays unverified meanwhile |
| Email OTP alone as first factor | Medium | Add passkeys (Fido2NetLib) |
| Jailbreak / tamper detection (MASVS-R) | Medium | Plan with App Attest |
| No penetration test, no DPIA | — | Required before production |
| Backend not deployed: TLS, WAF, secret storage, backups untested | — | Release checklist |

## Session 3 additions

- Login approvals: one-time 256-bit scan token (hashed), 2-minute lifetime, conditional claim (first account wins), signature by a Secure Enclave P-256 key that needs Face ID (`.biometryCurrentSet`), signed text includes request, client, code, challenge, transaction and decision. A reject signature can't be replayed as an approval. Services verify independently (`verifyApproval`).
- Payment approvals are bound to amount, currency and recipient; a login approval can't authorise a payment.
- Return URLs: exact match against the registered list; the outcome in the return URL is a hint only.
- Web SDK: QR rendered as `<img>` (SVG can't run script), request bound to the browser by HttpOnly cookie, client secret only on the server.
- logo.dev: only the publishable key is in the app; logo.dev sees service domains (disclosed, switch to turn off). **The secret key shared in chat must be rotated by the owner.**
- Approval sheet never appears over the lock screen.

## Session 4: bank-grade hardening

See `docs/BANK_GRADE_SECURITY.md` for the full PSD2 / MASVS / DORA mapping. Fixed this session: an approval key used
to outlive its device. A phone removed in Trusted Devices could still approve. Keys are now bound to the session
and switched off with it, and new devices wait 24 h before approving payments.
