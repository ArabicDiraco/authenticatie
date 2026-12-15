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

## Next (in order)

1. [ ] **Compile the iOS app in Xcode 26** and run `AuthenticatieTests` (blocked here: no Mac).
2. [x] iOS identity screens: intro/status, choose document, live MRZ scan + manual entry, review, submit (`e729a17`). Not compiled.
2b. [ ] Identity next: NFC chip reading (needs NFC entitlement), encrypted document upload, selfie + liveness via a licensed vendor (with explicit consent screen), reviewer tooling.
3. [ ] Encrypted document upload + retention policy (needs storage decision).
4. [ ] Passkeys: OpenIddict + Fido2NetLib backend, AuthenticationServices client.
5. [ ] Secure Enclave device keys + signed transaction approvals (API + wire `ApprovalRequestView`, which exists but is unreachable).
6. [ ] Docker/compose for the backend (no Docker daemon in this environment).
7. [ ] Recovery codes.

## Waiting on the owner

- Publisher name, Apple team, hosting/DNS/SMTP, verification vendor, official logo symbol (see `PROJECT_MASTER.md`).
