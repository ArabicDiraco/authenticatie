# Test report

Updated 2026-12-15, session 2. Only results that were actually run are listed as passed.

## Backend — `cd server && dotnet test` (PostgreSQL 16, real database per test class)

**131 passed, 0 failed, 0 skipped** (2026-12-15, user-data increment; run 6 times in a row after the teardown fix below). New: `UserDataTests` (22 cases incl. theories: every route needs sign-in; profile round trip, encrypted at rest, audit without values; profile and deletion isolation between users; ciphertext moved to another user can't be read; input validation; consents default off and are append-only in the database; export contents and step-up; deletion cancel → grace period → erase/keep/revoke, audit chain intact, address can sign up again; log out everywhere), `FieldEncryptionTests` (3: AAD binding, tamper, rotation, production key rules), 2 more `ProductionSafetyTests` (no field keys, step-up window too long). Mutation-checked: removing the step-up check fails 2 tests; removing the owner filter from cancel-deletion fails 1 test (that test was added because the first mutation run did not catch it). Test-infrastructure fix: dropping the per-test database occasionally failed with `42501 permission denied to terminate process` (a PostgreSQL background worker on the test database); teardown now retries up to 10× — this hit an unrelated test once and `UserDataTests` once before the fix. Manual smoke test against the running API: profile, consent, export (attachment, no-store), deletion request + cancel, database holds only `dev:…` ciphertext. Earlier: 102 after the security fixes; 88 at session 4 (session 4 adds the bank-grade device rules: new-device payment delay, session-bound keys, re-bind keeps trust, removed device starts over, cross-session refusal, production floors; mutation-checked: removing the session check or the payment delay makes tests fail. Session 3: incl. 14 `LoginApprovalTests`: QR login, pairwise subject, client isolation, claim races, payment binding and replay, return URLs, expiry, device-key proof, channel).

## SDK — `cd sdk/node && npm test`

**7 passed**: 4 offline (signature, transaction binding, foreign client, tampering) + 3 end to end against the real API in Development (QR login, Diro-app payment approval with channel "app", wrong secret).
Browser: `sdk/web/test/browser-e2e.cjs` in Chromium: widget shows QR + code, QR decodes to a valid `id.authic.org` link, approval signs the user in on the demo site ("via scanning the QR code"), a second browser gets 404. id.authic.org page: valid link opens `authentic://`, tampered code shows an error.

| Suite | Covers |
|---|---|
| `EmailSignInTests` | start/verify, rate limits per address and IP, wrong-code lockout incl. parallel guessing, expiry, single use, blocked users |
| `SessionTests` | refresh rotation, reuse detection, parallel refresh, logout scope, token expiry and tampering, audit chain integrity and append-only trigger |
| `AccountSecurityTests` (new) | session list scoped to the caller, revoke (incl. its tokens), 404 for another user's session, activity filtering and order, auth required |
| `IdentityVerificationTests` (new) | state machine rules; API start/current; 409 for a second open case; 8 parallel starts → exactly one case; DB trigger refuses `verified` via direct SQL until all checks pass |
| `ProductionSafetyTests` | Production refuses log email sender / missing keys / missing field-encryption keys / long step-up window |
| `UserDataTests`, `FieldEncryptionTests` (new) | profile, contacts, consents, export, deletion, log out everywhere, field encryption |
| `UnitTests` | crypto helpers, canonical JSON |

Mutation check: removing the user filter from session revoke makes `RevokeSession_OfAnotherUser_Is404` fail (verified, then restored).

Vulnerability scan: `dotnet list package --vulnerable --include-transitive` → none (after upgrading xunit 2.9.2 / Test.Sdk 17.12.0).

Manual smoke test (session 1): health, start 202, verify → tokens (ES256), `/v1/me`, reused code 410 — passed.

## iOS — Secure Browser rules compiled and run on Linux

`GovBrowserPolicy.swift` + `GovBrowserPolicyTests.swift` built as a Swift package in the official `swift:6.0-noble` Docker image: **9 passed, 0 failed** (2026-12-15). The rest of the iOS code (SwiftUI, WebKit, UIKit) needs Xcode and is still not compiled.

## iOS — **not run**

There is no Mac/Xcode in this environment, so the app has **never been compiled** and `AuthenticatieTests` have **never run**.

What was checked instead:
- TOTP/HOTP: the RFC 4226/6238 vectors used in `OTPTests.swift` were recomputed in Python — match.
- MRZ scan assembler: the four `MRZScanAssemblerTests` scenarios (passport among other text, ID card with spaces and «, misread frame rejected, format filter) reproduced in a Python port — all as expected. Synthetic test documents generated with valid check digits.
- MRZ: ICAO Doc 9303 specimen check digits and the "misread character" expectation recomputed in Python — match.
- Syntax: all Swift files parsed with tree-sitter-swift (`web-tree-sitter` 0.20.8 + `tree-sitter-wasms` 0.1.13). No errors except two known grammar gaps (`#Preview` macros, handled by substitution; a multi-line `|` expression in `TOTP.swift`). This does **not** check types or APIs.
- Visual: browser mockup of the redesign (`docs/preview/`), drawn from the tokens — not a screenshot.
