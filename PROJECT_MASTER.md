# AUTHENTIC — project master

Last updated: 2026-12-15 (end of autonomous session 2). Branch `claude/sweet-curie-y4iydd`.

AUTHENTIC is the security and authenticator app of the **Arabic Diraco** banking ecosystem. Domain: **authic.org** (not deployed). iOS app + ASP.NET Core 8 API + PostgreSQL.

## Status at a glance

| Area | State | Verified how |
|---|---|---|
| TOTP authenticator (QR, manual key, Keychain, Face ID lock) | Built | RFC 4226/6238 vectors in a Python port; Swift tests written, **not run** |
| Email sign-in API (code, ES256 tokens, refresh rotation, reuse detection, logout, audit chain) | Built | **67/67 backend tests pass** on PostgreSQL 16 + manual smoke test |
| iOS ↔ API (token refresh, revalidate, sign-out reason) | Built | **Not compiled** (no Xcode) |
| Sessions / trusted devices, revoke, security log | Built (API + iOS screens) | API tests pass; iOS not compiled |
| White minimal redesign, 1:1 to the design sheets, 3 tabs | Built | Swift syntax check (tree-sitter) + browser mockup; **not compiled** |
| Identity verification | Screens (choose, scan MRZ, review, status), MRZ parser, case state machine (API + DB trigger). Only the document type is sent; no upload yet | API tests pass; Swift not compiled; logic cross-checked in Python |
| Camera document scan, liveness, face match, NFC chip | **Not built** | Needs a licensed vendor / entitlement decisions |
| Push / transaction approvals | **Not built** | Approval screen is built (`ApprovalRequestView`) but nothing opens it until the approval service exists |
| Passkeys (OpenIddict + Fido2NetLib) | Not built | Libraries evaluated (licences OK) |
| Deployment | **None** | No DNS, TLS, hosting, SMTP, Apple team |

## Key documents

- `ARCHITECTURE.md` — components, data model, request flows
- `SECURITY_REPORT.md` — controls, threats, open risks
- `TEST_REPORT.md` — every test run and its result
- `API_DOCUMENTATION.md` + `docs/api/openapi-v1.json`
- `DEVELOPMENT_ROADMAP.md`, `TASK_QUEUE.md`, `NEXT_SESSION.md`, `RELEASE_CHECKLIST.md`
- `SBOM.md`, `docs/OPEN_SOURCE_EVALUATION.md`
- `docs/BLUEPRINT.md`, `docs/DESIGN_SYSTEM.md`, `docs/preview/AUTHENTIC-app-preview.png`

## Decisions still open (owner)

1. Publisher name on the App Store: Verificatie.nl or Arabic Diraco.
2. Apple developer team, and whether the bundle ID stays `nl.verificatie.authenticatie` (owner chose to keep it for now).
3. Hosting, DNS for authic.org, SMTP provider (costs: needs approval).
4. Identity-verification vendor for liveness / face match / document authenticity (paid; needs approval and a DPIA).
5. The official double-checkmark symbol file (not redrawn in code; still missing).
6. NL Wallet: only possible as a relying party via its verification server (no iOS SDK exists); needs a WRPAC certificate and community onboarding. Is it relevant for Arabic Diraco's users?
