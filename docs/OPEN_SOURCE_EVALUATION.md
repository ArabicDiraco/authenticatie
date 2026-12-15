# AUTHENTIC: open-source evaluation (2026-12-15)

**How this was checked.** This session could not use the GitHub REST API (`gh api` and api.github.com both returned 403, "access not enabled for this session"). So **star counts, GitHub release objects and security-advisory listings are not verified**. Everything else comes from anonymous git: shallow blobless fetches of each default branch (last commit), `git ls-remote` (tags), tag commit dates, and the LICENSE, README and manifest files at HEAD. `Faceplugin-ltd/FaceRecognition-Liveness-iOS` returned 404 / auth-required, so it does not exist publicly. The closest match, **`Faceplugin-ltd/FaceRecognition-LivenessDetection-iOS`**, was evaluated in its place.

## Per-repository findings

**1. keycloak/keycloak.** A full IAM server (Java/Quarkus, CNCF project), licensed Apache-2.0. Last commit 2026-12-14; latest tag 26.8.2 (2026-11-05). Very active. Apache-2.0 allows commercial and closed use; you must keep the NOTICE file and attributions. It can run on PostgreSQL. **REFERENCE ONLY / optional.** It is mature, but it adds a second (JVM) stack next to ASP.NET Core. Consider it only if you want a separate, standalone identity provider.

**2. zitadel/zitadel.** A full IAM product (Go + TypeScript). Licensed **AGPL-3.0-only** (its LICENSING.md says to contact them for a commercial license). Last commit 2026-12-14; tag v4.22.0 (2026-12-09). Active. Under AGPL, if you modify it and offer it over a network, you must publish the source of those changes. Using it unmodified as a separate service is generally fine, but it is a legal-review item. **AVOID** for a closed bank platform unless you buy a commercial license.

**3. ory/kratos.** A headless identity server (Go), licensed Apache-2.0. The last commit on the GitHub default branch is 2026-07-29; latest tag v26.2.0 (2026-03-20). The README pushes the "Ory Enterprise License" for guaranteed CVE fixes and enterprise builds. That points to slowing public maintenance (cause not verified). **REFERENCE ONLY.** Its self-service flow design is good to learn from, but it is a Go service outside your stack.

**4. supertokens/supertokens-core.** An auth core (Java), licensed **Apache-2.0 except `ee/`**. The `ee/` folder is under a proprietary "SuperTokens Enterprise License": production use needs a paid subscription. Last commit 2026-12-11; tag v12.5.2 (2026-12-11). Active. Its backend SDKs are Node, Go and Python, and the README lists no .NET SDK. **AVOID.** It does not fit the stack, and the paid features are mixed in.

**5. protonpass/ios-authenticator.** A full iOS TOTP app (Swift/SwiftUI plus a Rust core package), licensed **GPL-3.0-or-later**. Last commit 2026-12-11; tag 1.5.0 (2026-12-11). Active. Strong copyleft: copying its code into AUTHENTIC would force AUTHENTIC to be GPL. GPL is also widely considered at odds with App Store terms. **REFERENCE ONLY.** Read its architecture (layered local packages, widget, watch, autofill), but do not copy code.

**6. Attomus/attomus-otp.** A library: TOTP/HOTP (RFC 6238/4226) and `otpauth://` parsing in Swift and Kotlin. Licensed Apache-2.0. Requires iOS 16+; the only dependency is swift-crypto, and only on Linux. Last commit 2026-09-05; tag v1.1.0 (2026-07-12). Small project from a single vendor. **INTEGRATE (optional), or write your own.** TOTP is about 100 lines on CryptoKit `HMAC`, so pin a version and review it, or implement it yourself.

**7. brokenhandsio/swift-webauthn.** A **server-side** WebAuthn relying-party library for Swift (Vapor style), licensed Apache-2.0. The README now points to `swift-server/swift-webauthn`. Last commit 2026-11-20; tag 1.0.0-beta.4 (2026-11-20), still pre-1.0. **AVOID for AUTHENTIC.** The iOS client should use **AuthenticationServices** (`ASAuthorizationPlatformPublicKeyCredentialProvider`), and the .NET backend should use Fido2NetLib.

**8. OWASP/owasp-mastg.** Documentation: the mobile security testing guide, tests and demos. Licensed CC-BY-SA-4.0. Last commit 2026-12-12; tag v2.0.0 (2026-06-29). Active. Share-alike applies only if you redistribute adapted text; it does not affect app code. **USE AS CHECKLIST**, together with MASVS L2 + R, which is appropriate for a banking app.

**9. masadchattha/IDVKit.** A Swift SPM library for eMRTD NFC (BAC/PACE, passive and active authentication), MRZ OCR, MobileFaceNet face match and ARKit liveness. Licensed MIT, with BSD-2-Clause OpenJPEG vendored in. Dependencies: swift-asn1, swift-certificates, swift-crypto, BigInt. **Requires iOS 18+**, which conflicts with AUTHENTIC's iOS 17 minimum. 1.0.0 (2026-10-15) has a single maintainer and is new. It ships no CSCA master list and does no CRL checks. The provenance and license of the MobileFaceNet model weights are not verified. **REFERENCE ONLY for now.** A good blueprint for Core NFC ePassport reading. Integrate only after a security review, raising the minimum to iOS 18, and checking the weights' license.

**10. Faceplugin-ltd/ID-Document-Recognition-iOS.** A demo app for a **closed binary SDK** (`docsdk.framework`, downloaded from Google Drive). The LICENSE file says "Proprietary — FacePlugin Ltd." License keys are offline and bound to your bundle ID, and the demo key expires 2027-08-12. Last commit 2026-09-28; no tags. **AVOID**, or at most evaluate it as a commercial vendor. The binary is opaque, it is distributed outside a package manager, and it needs a paid key. Vision OCR plus Core NFC covers the need.

**11. youssefsz/document-scanner-native-ios-app.** A full SwiftUI app (DocScanner on the App Store), licensed MIT. On-device OCR, encrypted vaults unlocked with biometrics, iOS 16+. Last commit 2026-11-15; no tags. Single maintainer. **REFERENCE ONLY.** Its `docs/SECURITY_DESIGN.md` and VisionKit usage patterns are useful. Use **VisionKit `VNDocumentCameraViewController`** and **Vision `VNRecognizeTextRequest`** directly.

**12. Mattijah/QKMRZScanner.** An MRZ scanner library, licensed MIT. Depends on SwiftyTesseract 3.1.x and QKMRZParser; CocoaPods first. Last commit and tag v3.1.0 on 2024-11-19, so **stale (about 2 years)**. **AVOID** as a dependency. Vision text recognition plus a small ICAO 9303 MRZ parser with check-digit validation is better. QKMRZParser (MIT) is a reasonable reference for the parser.

**13. Faceplugin-ltd/FaceRecognition-LivenessDetection-iOS** (substitute for the missing repo). A Swift wrapper plus a **closed engine** (`runtime.zip` from Releases). There is **no LICENSE file in the repo**. A key bound to your bundle ID is required, obtained by contacting the vendor. Last commit 2026-12-04. **AVOID** as an OSS choice; it is a paid proprietary SDK. Passive face liveness on a self-built path is a hard, high-risk area. If you need it, buy a certified vendor (ISO 30107-3 PAD-tested) under a proper contract.

**14. minbzk/nl-wallet.** A full product: the Dutch government EUDI wallet. Built from **Flutter/Dart** (`wallet_app`), a **Rust** core (`wallet_core`, bridged with flutter_rust_bridge, with UniFFI for platform_support) and **Rust servers** (`wallet_provider`, `pid_issuer`, `verification_server`, `issuance_server`). `wallet_web` is a JS/TS frontend helper. Licensed **EUPL-1.2** (code) and **CC0-1.0** (docs). Last commit 2026-12-14; tag v0.7.2 (2026-11-12), so pre-1.0. The README says public availability is expected in **2027** and that it is aimed at Dutch nationals.
- **No embeddable iOS SDK exists.** The wallet is its own app. A third party integrates as:
  - **Verifier (relying party):** you self-host the Rust `verification_server` (Docker; PostgreSQL optional for session state; HSM optional). Your backend calls its *requester* API to start a session and receives `session_url`, `engagement_url` and `disclosed_attributes_url`. Your frontend shows a QR (cross-device) or opens a universal link (same-device), and polls the status (CREATED → WAITING_FOR_RESPONSE → DONE: SUCCESS / FAILED / CANCELED / EXPIRED). Your backend then fetches the disclosed attributes. The protocol is **OpenID4VP** with **SD-JWT VC or ISO 18013-5 mdoc**. From a native iOS app, the same-device flow means: backend creates the session → the app opens the universal link → the app or backend polls. `wallet_web` is "expected" for web, and there is no native equivalent.
  - **Issuer:** run `issuance_server` (OpenID4VCI, disclosure-based issuance). You need a Technical Attestation Schema, issuer, TSL, WRPAC and WRPRC certificates, and a P-256 ECDH key for encrypted credential requests.
  - **Certificates and onboarding:** you need a **WRPAC** (wallet relying-party access certificate) signed by a CA, plus a published CRL. The wallet rejects a WRPAC whose CRL is missing or invalid. Local development uses `wallet_ca` (`cargo`). To test against the official backends and TestFlight/beta apps you must join the **NL Wallet Community** (EDI Pleio onboarding) and share your CA certificate. Production registration terms are not verified.
  - **RP rules:** you must state a purpose for each request; no tracking; GDPR and WCAG apply; you must use the "NL Wallet" branding on the call-to-action.
- EUPL-1.2 is copyleft, but compatible with GPL, AGPL and others. Running an unmodified `verification_server` as a separate service creates no obligation for AUTHENTIC's code (have legal confirm).
- **Recommendation: REFERENCE ONLY now. Plan as an RP integration** (server side) only if Arabic Diraco has Dutch/EU users. Do not embed or fork the app.

**Backend libraries (.NET)**
- **passwordless-lib/fido2-net-lib** (Fido2NetLib): MIT, .NET Foundation. Last commit 2026-11-11, which bumped System.Formats.Cbor for GHSA-vmv3-wvjp-wqpj. Latest stable tag v4.0.0 (2025-08-29). **INTEGRATE.**
- **openiddict/openiddict-core**: Apache-2.0. Last commit 2026-12-14; stable 7.10.1 (2026-12-03), with 8.0.0-preview.8 also available. Very active. Works with an EF Core / PostgreSQL store. **INTEGRATE.**

**Use native Apple frameworks instead of third-party code for:**
- Passkeys: AuthenticationServices
- Biometric gating: LocalAuthentication plus Keychain `SecAccessControl` (`.biometryCurrentSet`)
- Device-bound keys: Secure Enclave via `SecureEnclave.P256` in CryptoKit
- HMAC/TOTP: CryptoKit
- Document capture: VisionKit
- MRZ OCR: Vision
- ePassport chip: Core NFC `NFCTagReaderSession` (ISO 7816), which needs the NFC entitlement and AID list in Info.plist
- Device integrity: App Attest / DeviceCheck

## (a) Summary table

| # | Repo | Type | License (SPDX) | Last commit | Latest tag | Verdict |
|---|---|---|---|---|---|---|
|1|keycloak|IAM server (Java)|Apache-2.0|2026-12-14|26.8.2|REFERENCE ONLY|
|2|zitadel|IAM server (Go)|AGPL-3.0-only|2026-12-14|v4.22.0|AVOID|
|3|ory/kratos|Identity server (Go)|Apache-2.0|2026-07-29|v26.2.0|REFERENCE ONLY|
|4|supertokens-core|Auth core (Java)|Apache-2.0 + proprietary `ee/`|2026-12-11|v12.5.2|AVOID|
|5|protonpass/ios-authenticator|iOS app|GPL-3.0-or-later|2026-12-11|1.5.0|REFERENCE ONLY|
|6|attomus-otp|Swift/Kotlin lib|Apache-2.0|2026-09-05|v1.1.0|INTEGRATE (optional)|
|7|swift-webauthn|Server lib (Swift)|Apache-2.0|2026-11-20|1.0.0-beta.4|AVOID|
|8|owasp-mastg|Docs|CC-BY-SA-4.0|2026-12-12|v2.0.0|USE AS CHECKLIST|
|9|IDVKit|Swift lib (iOS 18+)|MIT|2026-10-15|1.0.0|REFERENCE ONLY|
|10|FacePlugin ID-Doc iOS|Demo + closed SDK|Proprietary (LicenseRef)|2026-09-28|none|AVOID|
|11|document-scanner app|iOS app|MIT|2026-11-15|none|REFERENCE ONLY|
|12|QKMRZScanner|iOS lib|MIT|2024-11-19|v3.1.0|AVOID|
|13|FacePlugin Face+Liveness iOS|Demo + closed SDK|No LICENSE file (proprietary)|2026-12-04|n/a|AVOID|
|14|nl-wallet|Wallet product|EUPL-1.2 / CC0-1.0|2026-12-14|v0.7.2|REFERENCE ONLY (RP later)|
|–|fido2-net-lib|.NET lib|MIT|2026-11-11|v4.0.0|INTEGRATE|
|–|openiddict-core|.NET lib|Apache-2.0|2026-12-14|7.10.1|INTEGRATE|

Stars and security advisories: not verified (API blocked).

## (b) Recommended integration plan
1. **Backend:** use OpenIddict (authorization code + PKCE, token storage in PostgreSQL through EF Core) and Fido2NetLib for passkey registration and assertion. Store credential IDs, public keys and sign counts in PostgreSQL.
2. **iOS:**
   - Passkeys through AuthenticationServices (associated domains `webcredentials:`).
   - A Secure Enclave key plus App Attest to bind the device.
   - LocalAuthentication for step-up.
   - TOTP on CryptoKit (or AttomusOTP pinned to an exact version).
3. **KYC:** VisionKit capture → Vision MRZ OCR with check-digit validation → Core NFC eMRTD reading with passive and active authentication, using IDVKit as the design reference. Verify the SOD/CSCA chain **on the server** against an ICAO/national CSCA master list. If you need face liveness, use a contracted, PAD-certified vendor.
4. **Assurance:** map every feature to MASVS L2/R and run the MASTG tests before each release.
5. **EUDI (later):** run NL Wallet's `verification_server` as an OpenID4VP RP behind the .NET backend for EU/Dutch users, once you have joined the community and obtained a WRPAC.

## (c) SBOM: recommended dependencies

| Component | Ecosystem | License |
|---|---|---|
| OpenIddict (openiddict-core 7.10.x) | NuGet | Apache-2.0 |
| Fido2.AspNet / Fido2 (fido2-net-lib 4.0.x) | NuGet | MIT |
| Npgsql.EntityFrameworkCore.PostgreSQL | NuGet | PostgreSQL (not verified in this run) |
| AttomusOTP 1.1.0 (optional) | SPM | Apache-2.0 |
| Apple AuthenticationServices, LocalAuthentication, CryptoKit, Security, VisionKit, Vision, CoreNFC, DeviceCheck | iOS SDK | Apple SDK terms |
| NL Wallet verification_server (future, separate service) | Docker/Rust | EUPL-1.2 |
| OWASP MASTG/MASVS (process only) | docs | CC-BY-SA-4.0 |

## (d) Open questions and risks
- Stars, GitHub releases and advisories were not verified. Re-run with API access, and check GHSA/OSV for each pinned version.
- IDVKit needs iOS 18; AUTHENTIC targets 17. The MobileFaceNet weights' license and provenance are unknown.
- Neither FacePlugin repo is open source. Pricing, key lifecycle and audit evidence are unknown.
- The NL Wallet is pre-1.0 (public launch 2027) and limited to Dutch nationals. It is not clear it is relevant to Arabic Diraco users. Production RP registration terms and the WRPAC CA hierarchy for production are not verified.
- Which CSCA master-list source is acceptable for the jurisdictions Arabic Diraco serves.
- Zitadel (AGPL) and SuperTokens `ee/` need legal sign-off if anyone proposes them later.
- Kratos's public maintenance cadence is unclear (no commits since 2026-07).
- OpenIddict 8.x is in preview, so plan the move from 7.x to 8.x.
