# TASKS

Persistent checklist. Mark `[x]` only when the task is done **and** tested. Detailed design: `docs/BLUEPRINT.md`.

## Phase 1 — Architecture
- [x] Audit existing project (`docs/BLUEPRINT.md` §1)
- [x] Architecture, data model, threat model, API contracts (`docs/BLUEPRINT.md`)
- [x] Design system with house-style tokens and components (`docs/DESIGN_SYSTEM.md`)
- [x] AUTHENTIC wordmark (`brand/`)
- [x] Arabic Diraco ecosystem positioning (`docs/BLUEPRINT.md` §2a)
- [x] Browser preview of the iOS screens (`docs/preview/`)
- [ ] Owner approval of blueprint and tab navigation — *waiting on owner*

## Phase 2 — Core authentication
- [ ] Backend solution `server/` (ASP.NET Core 8, PostgreSQL, EF Core migrations)
- [ ] `POST /v1/auth/email/start` (hashed codes, expiry, attempt limit, rate limit, no enumeration)
- [ ] `POST /v1/auth/email/verify` (constant-time compare, issues tokens)
- [ ] `POST /v1/auth/token/refresh` (rotation + reuse detection revokes the family)
- [ ] `POST /v1/auth/logout` (revokes session)
- [ ] Development email sink (log/file) behind `IEmailSender`; real provider configurable
- [ ] Backend unit + integration tests against real PostgreSQL
- [ ] OpenAPI document
- [ ] iOS: `APIClient` with access token, automatic refresh, logout call
- [ ] iOS: unit test target (TOTP RFC vectors, Base32, otpauth parsing, email validation)
- [ ] Passkeys (WebAuthn) — backend + iOS
- [ ] Recovery codes

## Phase 3 — Arabic Diraco integration
- [ ] Activation with a Diraco account (QR) — needs Diraco backend contact
- [ ] SMS OTP — needs SMS provider
- [ ] Secure Enclave device key + device registration
- [ ] APNs push — needs Apple Developer account and APNs key
- [ ] Sign-in push approval with number matching
- [ ] Transaction approval with dynamic linking + QR fallback
- [ ] Sessions, devices and revocation screens
- [ ] Activity history

## Later phases
See `docs/BLUEPRINT.md` §9.
