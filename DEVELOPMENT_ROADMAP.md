# Development roadmap

| Phase | Content | State |
|---|---|---|
| 1. Core authenticator | TOTP, QR, Keychain, Face ID lock | Done (iOS uncompiled) |
| 2. Account & sessions | Email OTP sign-in, tokens, refresh, logout, audit log, devices, security log | Done (API tested; iOS uncompiled) |
| 3. Design | White minimal redesign, 1:1 to the three design sheets, 3 tabs (Home, Authenticator, Profile), dark mode | Done (mockup; iOS uncompiled) |
| 4. First build | Compile in Xcode, fix errors, run unit tests, TestFlight internal | **Next** — needs a Mac + Apple team |
| 5. Passkeys | OpenIddict + Fido2NetLib, AuthenticationServices, associated domains on authic.org | Planned |
| 6. Device binding & approvals | Secure Enclave key per device, App Attest, push (APNs), signed transaction approvals with amount/currency/recipient | Planned |
| 7. Identity verification | Capture UI (VisionKit/Vision), MRZ (done), NFC chip reading, upload with encryption + retention, vendor liveness/face match, reviewer tools | Foundations done |
| 8. Arabic Diraco integration | OIDC provider for Arabic Diraco, approval API for payments | Planned |
| 9. Production | Hosting, DNS, TLS, SMTP, monitoring, pen test, DPIA, App Store | Needs owner approval (costs) |
| Later | NL Wallet relying party (if EU users), recovery codes, encrypted backup | Evaluate |
