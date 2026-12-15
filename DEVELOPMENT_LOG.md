# DEVELOPMENT LOG

Newest entries first. Each entry: what changed, how it was verified, the commit.

## 2026-12-15 — Secure Browser: EU countries, logos, sign-in apps

- 31 government sign-in sites in 17 EU countries + EU Login, picked by country; rows show logo, name, short URL and "Log in"; address bar shows the site's logo, name and country. Start page restyled like Home.
- App links from an allowed government page (ID apps) open after the user confirms; the app-missing case shows a message.
- `GovBrowserPolicyTests` extended to 9 tests and run with real Swift 6.0 (Docker on Linux): all pass. View and WebKit model not compiled (no Xcode). Third-party identity providers (itsme, BankID, SPID, banks) remain blocked until reviewed.

## 2026-12-15 — User identity platform, first increment (backend)

- Own AUTHENTIC backend per the owner's direction (ASP.NET Core + PostgreSQL; OpenIddict planned for the protocols). New schema `profile`: field-encrypted profile (AES-256-GCM, user + field bound), append-only consents (DB trigger), deletion requests (one pending per user).
- Endpoints under `/v1/users/me`: profile, contacts, consents, export (step-up), deletion request/cancel (step-up), plus `DELETE /v1/sessions` (log out everywhere). Background `AccountDeletion` after 30 days: erases profile, emails, passkeys; revokes sessions/tokens/device keys; keeps the pseudonymous audit trail, consents, verification outcomes and approvals for legal retention (period = owner/legal decision).
- Production refuses to start without field keys or with a step-up window > 15 min.
- 131 backend tests pass (29 new), mutation-checked; manual smoke test on the local API. OpenAPI regenerated. Docs: `docs/DATABASE_SCHEMA.md`, `docs/PRIVACY.md`, `docs/IDENTITY_PLATFORM.md`, API_DOCUMENTATION.
- Not done: iOS screens for these endpoints, OpenIddict, admin console, phone numbers (SMS provider cost), document store.

## 2026-12-15 — Security testing toolchain (first real scan run)

- Installed and ran: Gitleaks, TruffleHog, Semgrep, Trivy, Nmap, Nuclei, ffuf, sqlmap, Wapiti, testssl.sh, OWASP ZAP (Docker). Against the repository and the local API only (`security/scope.json`).
- Verified and fixed 4 findings (AUTH-2026-001..004): security headers / no-store on tokens, 500 on malformed JSON in Development, OpenAPI in production, widget app-link scheme. 1 open informational (production TLS policy). 6 new regression tests, mutation-checked; 102 backend tests pass. ZAP rerun: 0 warnings.
- `security/` (scope check, scan runner, aggregator + release gate, triage), `.github/workflows/security.yml`, SECURITY_* docs, VULNERABILITY_REGISTER.md, CERTIFICATES.md.
- Brand: 6 stickers and 10 feature icons (SVG + PNG), `brand/tools/make_stickers.js`.

## 2026-12-15 — Secure Browser (government sign-in only)

- Private, sandboxed in-app browser that opens only government sign-in sites (DigiD, MijnOverheid, Belastingdienst, UWV, DUO, SVB, Rijksoverheid, eHerkenning, EU Login). Start page modelled on the owner's browser screenshot, in Diro style.
- Non-persistent data store per session, navigation allow-list plus WebKit content rules (block all, allow list), no pop-ups/downloads/camera/microphone, screen-capture cover, fails closed.
- `GovBrowserPolicyTests`, `docs/SECURE_BROWSER.md`, mockup `AUTHENTIC-browser-preview.png`. Syntax-checked only.

## 2026-12-15 — Welcome screen and passkey sign-in

- New first screen: clean white, AUTHENTIC logo, "Sign in", Terms of Use / Privacy Policy footer (own branding, not the GitHub concept's).
- Sign-in is now email → email code → passkey. The first sign-in creates a passkey; after that the email code alone gives no session.
- Server: Fido2NetLib 4.3.3 (MIT), tables `auth.passkeys` and `auth.passkey_ceremonies`, `POST /v1/auth/passkey`, `/v1/passkeys` (create, list, remove; last one can't be removed). 8 new tests with a software authenticator; 2 mutation checks (one gap found and closed). Full suite 96 passed. OpenAPI regenerated, SBOM updated, no vulnerable packages.
- iOS: `PasskeyAuthenticator` (AuthenticationServices), `WelcomeView`, `PasskeyStepView`, new onboarding path, `PasskeyChallengeTests`. Syntax-checked only; needs the paid team's associated domain and the AASA file (templates in `docs/templates/`).

## 2026-12-15 — Diro style and EU Digital Identity Wallet

- Restyled to match the Diro app: Diro palette, capsule buttons, borderless grey cards, large left titles, Diro-style Home (blue gradient header, security score, quick actions).
- EU Digital Identity Wallet on EUDI Wallet Kit 1.3.2 (Apache-2.0, SPM, exact version). The EUPL reference app was evaluated and deliberately not copied (owner chose Wallet Kit).
  - `Authenticatie/Wallet/`: `EUWallet` (issuance from the EU test issuer, credential offers, OpenID4VP presentation, delete), `WalletProviderClient` (wallet and key attestations), `WalletLink` (QR and link recognition).
  - Screens: EU Wallet list, document details (hidden until shown, concealed in screen capture), the offer sheet and the share sheet (verifier trust, optional toggles, Face ID). Routed from Scan QR, `onOpenURL`, Home quick actions and Profile.
  - Security settings: reader trust enforced, issuer trust enforced, signed metadata required, user authentication for every issue and share.
  - `WalletLinkTests`, `docs/EU_WALLET.md`, SBOM with the full transitive tree, mockup sheet `AUTHENTIC-wallet-preview.png`.
  - Not compiled (no Mac); only the syntax check passed.

## 2026-12-15 — Session 4: bank-grade hardening (Diraco)

- Found and fixed: approval keys weren't tied to a session, so "remove device" didn't stop that phone from approving.
- Server: session-bound keys, 24 h new-device payment delay, trust kept on re-login with the same Secure Enclave key, production floors. Migration backfills trust dates and switches off unbound keys (checked on a database with existing keys). 88 tests, 2 mutation checks.
- iOS: key re-binding after sign-in, "device too new" message, jailbreak heuristics block payments, codes hidden during screen recording, scam warning. Syntax-checked only.
- `docs/BANK_GRADE_SECURITY.md`.

## 2026-12-15 — Autonomous session 3 (overnight)

- **Login with AUTHENTIC** finished end to end. Server: `channel` ("qr"/"app") in state and result, so a service knows whether the user scanned a web QR or used its app's button. 81 backend tests pass.
- **iOS:** approval flow wired (QR scan, `authentic://login/...` deep link, Face ID signature), return to the calling app with `authentic_request`/`authentic_status`, scan button on Home, logo.dev logos, explicit launch screen and edge-to-edge background against the black-band issue. Syntax-checked only.
- **SDKs:** `sdk/node` (7/7 tests incl. 2 e2e against the real API), web widget tested in Chromium (QR decoded from the page, approval, session shows channel; a second browser can't hijack the request), Swift package (syntax only), id.authic.org fallback page (tested).
- **Brand:** logo pack in four colours, new app icon (no SF Symbols, not the official symbol), six 1320×2868 App Store screenshot mockups.

## 2026-12-15 — 1:1 copy of the three design sheets

- Owner asked to keep the style of IMG_0840/0841/0842 1:1. Layouts copied screen by screen; data stays real. Where the design shows things that don't exist, the same layout says so instead of faking it: selfie & face match ("Not available yet", camera not opened), FIDO2 keys / push alerts ("Not available yet"), no phone number, no "member since", no certificate download, no "Level 2" or fixed "98%". The design's 6-box passcode on the lock screen is omitted (AUTHENTIC has no passcode of its own; the system sheet falls back to the device passcode).
- Tabs 5 → 3 (Home, Authenticator, Profile); Trusted Devices, Security Log and new Security Settings sit under Profile and are linked from Home cards. The empty Approvals tab is gone; `ApprovalRequestView` (design's Push Approval, shows amount/currency/recipient for payments, expiry countdown) exists but nothing opens it.
- New real setting: Auto-Lock (Immediately / 1 min / 5 min), timed on the monotonic clock so changing the device clock can't skip it; the app-switcher cover is unchanged.
- Identity flow: Select Document now selects + Continue; scan has frame corners, tips, torch and a shutter that enables only once all MRZ check digits pass and takes one in-memory photo; Review Capture shows the photo and three computed checks; submission moved to the selfie step; processing screen shows the server's checks, ring = share of steps really done.
- Verified: tree-sitter syntax check (only the known TOTP grammar gap); new unit tests for device model/OS, log outcomes, auto-lock options (not run: no Mac). Mockups re-rendered as three sheets mirroring the design: `docs/preview/AUTHENTIC-{app,security,identity}-preview.png`.

## 2026-12-15 — iOS 26 Liquid Glass

- Tab bar: standard `TabView`, so building with the iOS 26 SDK gives the floating Liquid Glass bar; added `tabBarMinimizeBehavior(.onScrollDown)` (iOS 26 only). Copy toast and the scan hint panel use `glassEffect` on iOS 26, a material on iOS 17–18. Content stays solid (Apple: glass is for the control layer). Now requires Xcode 26 to build. Not compiled here.

## 2026-12-15 — Identity verification screens

- Five screens (`e729a17`): intro with steps → choose document → live MRZ scan (VisionKit text, on device, accepted only with all check digits valid; manual entry fallback) → review (blocks expired / misread / wrong document type; user confirms) → pending status from the server. Selfie/liveness shown as "not available yet". Profile and Home show the real status; "Verified" only when the server says so and every check passed.
- Tests: `IdentityFlowTests.swift` (assembler, document kinds, verification model) with synthetic Utopia documents; scenarios cross-checked with a Python port. Swift not compiled. Mockup: `docs/preview/AUTHENTIC-identity-preview.png`.

## 2026-12-15 — Autonomous session 2

- **iOS ↔ API** (`25e94b3`): refresh 60 s before expiry with a shared in-flight refresh, retry once on 401, revalidate on foreground, sign-out reason on the email screen, server logout. Not compiled.
- **iOS unit tests** (`9ef91e0`): new `AuthenticatieTests` target + shared scheme; RFC vectors cross-checked in Python. Not run.
- **SBOM + licences** (`c10d410`): `SBOM.md`; upgraded test packages that pulled in two High advisories; scan now clean; 50/50 tests still pass. Open-source evaluation saved (`docs/OPEN_SOURCE_EVALUATION.md`): NL Wallet has no iOS SDK.
- **API: devices & security log** (`3d8eaaf`): `GET/DELETE /v1/sessions`, `GET /v1/me/activity`; 7 tests; ownership mutation-checked.
- **Redesign** (`274362a`, `790a876`): white minimal palette, separate dark mode, tab bar (Home, Authenticator, Approvals, Devices, Profile), wordmark with green seal, English UI. Real data only; Approvals is an honest empty state. Syntax-checked with tree-sitter; mockup rendered.
- **Identity verification foundations** (`beedb29`): MRZ parser (TD1/TD3) with specimen tests; verification cases with a state machine that can't reach `verified` without four passed checks, enforced also by a DB trigger and a unique open-case index; 10 tests. 67/67 pass.
- **Status files** reorganised to the requested names (`PROJECT_MASTER`, `ARCHITECTURE`, `DEVELOPMENT_ROADMAP`, `TASK_QUEUE`, `SECURITY_REPORT`, `RELEASE_CHECKLIST`, `NEXT_SESSION`).

## 2026-12-15 — Autonomous session 1

- **Preview:** rendered a browser mockup of eight iOS screens from the design tokens (`docs/preview/`). Verified visually. It exposed a real bug: empty code boxes had the same colour as the screen background and were invisible. **Fixed** (white boxes with a hairline border). Commit `0336e5c`.
- **Status files:** created the first status files (later renamed, see session 2).

## Before this session (summary)

- Xcode project, TOTP authenticator (algorithm checked against RFC 6238 vectors in a Python port), QR scanning, Keychain storage, Face ID lock.
- Email sign-in screens (email → code → verified) with a Debug-only local stand-in.
- Code-entry and account-card designs from the owner's references.
- House style design system, AUTHENTIC name and wordmark, blueprint and Arabic Diraco positioning.
