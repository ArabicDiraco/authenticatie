# Task queue

## Done this session (2026-12-15, session 2)

- [x] iOS ↔ API: token refresh, revalidate on foreground, sign-out reason (`25e94b3`)
- [x] iOS unit-test target: RFC vectors, Base32, otpauth, email, date/device decoding, MRZ (`9ef91e0`, `beedb29`)
- [x] authic.org applied in code and docs (`c10d410`)
- [x] Open-source & licence evaluation, SBOM, vulnerable test packages upgraded (`25e94b3`, `c10d410`)
- [x] API: sessions list/revoke, security log (`3d8eaaf`)
- [x] White minimal redesign with 5 tabs + mockup (`274362a`, `790a876`)
- [x] Identity verification foundations: MRZ parser, case state machine + DB trigger (`beedb29`)
- [x] 1:1 restyle to the three design sheets (IMG_0840/0841/0842): 3 tabs, Home cards, Authenticator cards, Scan QR, Trusted Devices, Security Settings (real Auto-Lock), Profile & Verification, Security Log timeline, identity flow with shutter + review capture, honest selfie step, processing screen; push approval screen built but not wired. Not compiled.

## Done this session (2026-12-15, session 3, overnight)

- [x] Log in with AUTHENTIC, backend: services (client secret), login requests with link `id.authic.org/{hash}/{id}/{token}/{code}`, QR SVG, claim/approve/reject, Secure Enclave device keys with proof of possession, payment approvals bound to amount/currency/recipient, `channel` qr/app in the result (`19dbd47` + this session). 81 tests.
- [x] iOS: approvals wired (scan or `authentic://` link → approval sheet → Face ID signature), scan button on Home, approvals in the security log, full-screen fix (explicit launch screen + edge-to-edge background) (`03ac601`). Not compiled.
- [x] logo.dev service logos with local cache, monogram fallback, privacy toggle; publishable key only (`03ac601`).
- [x] Logo pack (white/black/blue/navy), new app icon (light/dark/tinted), 6 App Store screenshots (mockups) (`946f638`).
- [x] SDKs: Node server helper + reference backend, web button/QR widget, Swift package for Diro, id.authic.org fallback page, integration guide and Diro prompt (`sdk/`, `docs/LOGIN_WITH_AUTHENTIC.md`, `sdk/PROMPT_DIRO.md`). Node + browser tested end to end.

## Done (session 4: bank-grade hardening for Diraco)

- [x] Approval keys bound to the sign-in session; switched off on logout, device removal and refresh-token theft.
- [x] New devices: logins at once, payments after 24 h (production floor 1 h; request lifetime ≤ 5 min enforced).
- [x] Same iPhone re-binds its Secure Enclave key after re-login and keeps its trust; a removed phone starts over.
- [x] iOS: jailbreak/hooking heuristics (payments blocked), codes hidden during screen recording, scam warning on payments.
- [x] `docs/BANK_GRADE_SECURITY.md`: PSD2 RTS, MASVS L2+R, DORA mapping and the owner's list. 88 backend tests.

## Done (session 5: logos)

- [x] Logos: 200+ issuer names in `Resources/ServiceDomains.json`, every domain checked live against logo.dev (179/181; diraco.com and authic.org have none → bundled `BrandAuthentic`, slot `BrandDiraco`). Smarter name matching ("GitHub, Inc.", "Microsoft account", URLs, company e-mail). White logo tile in dark mode. Network errors no longer hide a logo until restart. `tools/check_logos.py`.

## Next (in order)

1. [x] The iOS app compiles in CI (Xcode 26.6). `AuthenticatieTests` run in the `ios-tests` workflow.
2. [x] iOS identity screens: intro/status, choose document, live MRZ scan + manual entry, review, submit (`e729a17`). Not compiled.
2b. [ ] Identity next: NFC chip reading (needs NFC entitlement), encrypted document upload, selfie + liveness via a licensed vendor (with explicit consent screen), reviewer tooling.
3. [ ] Encrypted document upload + retention policy (needs storage decision).
4. [x] Passkeys: sign-in step plus a list to add and remove them (Security Settings). Works on a phone only with a paid Apple team + AASA.
5. [x] Secure Enclave device keys + signed transaction approvals (done; verify on a real iPhone).
5b. [ ] Host id.authic.org fallback page + Associated Domains (needs owner hosting/DNS and a paid Apple team).
5c. [x] Show/revoke approval keys and sign out all other devices in Trusted Devices; personal details, data export and account deletion in Profile.
6. [x] Docker setup for the backend with HTTPS, backup and guide (`deploy/`, `docs/DEPLOY.md`).
7. [x] Recovery codes (`docs/PASSKEYS.md`): 10 single-use codes, payments wait 24 h after use.

## Waiting on the owner

- Publisher name, Apple team, hosting/DNS/SMTP, verification vendor, official logo symbol (see `PROJECT_MASTER.md`).
