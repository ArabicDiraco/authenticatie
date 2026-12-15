# Architecture

```
iOS app (SwiftUI, iOS 17)                       authic.org (planned)
 ├─ Onboarding: email → code → verified          api.authic.org — ASP.NET Core 8 minimal API
 ├─ RootTabView                                    ├─ /v1/auth/*        email OTP, refresh, logout
 │   Home · Authenticator · Approvals ·            ├─ /v1/me, /v1/me/activity
 │   Devices · Profile (Security log)              ├─ /v1/sessions[/id] list / revoke
 ├─ AuthSession  (Keychain tokens, refresh) ──────►├─ /v1/identity/verifications
 ├─ AccountSecurityAPI                             └─ /health, /openapi/v1.json
 ├─ AccountStore (TOTP secrets, Keychain,                 │
 │   this device only, never sent anywhere)               ▼
 ├─ AppLock (LocalAuthentication)                 PostgreSQL 16
 └─ Identity/MRZParser (on device)                 identity.users, user_emails, verification_cases, verification_checks
                                                   auth.otp_challenges, sessions, refresh_tokens
                                                   audit.audit_events (hash chain, append-only trigger)
```

## Principles

- **TOTP secrets never leave the device.** The server knows nothing about the user's authenticator accounts.
- **Server is the source of truth for security state:** sessions, devices, activity and verification status come from the API; the app never invents them.
- **Defence in depth for anything that grants trust:** rules in code *and* in the database (audit append-only trigger; verification `verified` trigger; unique index for one open case).
- Every security event is written to the hash-chained audit log inside the same transaction as the change.

## Tokens

- Access: ES256 JWT, 10 minutes, claims `sub`, `sid`, `jti`; every request checks the session isn't revoked.
- Refresh: opaque 256-bit, stored as SHA-256, 30 days, single use, rotated in a family; reuse revokes the session.
- iOS refreshes 60 s before expiry; concurrent callers share one refresh; on 401 it refreshes once and retries.

## Identity verification (target design)

`pending` → (document processing fills checks) → `manual_review` → `verified` | `rejected`.
Required checks: `document_authenticity` (NFC chip passive authentication or vendor), `data_consistency` (MRZ check digits + visual zone match), `liveness` (active, certified vendor), `face_match`. Built so far: the state machine with DB enforcement, the user endpoints, the on-device MRZ parser. Not built: capture UI, upload/storage (encrypted, retention limits), processing, reviewer tooling.

## Transaction approval (target design, not built)

Device key in the Secure Enclave registered per device. Each approval request carries amount, currency, recipient and a nonce; the app shows exactly those and signs their canonical hash after Face ID. The server verifies the signature against that exact transaction (dynamic linking, PSD2-style). A generic "approve" can never authorize a different transaction. See `docs/BLUEPRINT.md` §2a.
