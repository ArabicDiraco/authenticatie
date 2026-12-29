# Release checklist

Nothing below may be done without the owner's explicit approval where it costs money, publishes, or touches production.

## Build & test
- [ ] iOS builds in Xcode 26 without warnings that matter; `AuthenticatieTests` pass
- [ ] Manual test on a real iPhone: sign-in, refresh after 10 min, sign out, revoke from another device, QR scan, Face ID lock, dark mode, Dynamic Type, VoiceOver
- [ ] `dotnet test` green against PostgreSQL 16
- [ ] OWASP MASVS L2 + R checklist; external penetration test
- [ ] `dotnet list package --vulnerable` clean; `SBOM.md` current

## Backend production
- [ ] Hosting chosen and approved (cost) — `api.authic.org` DNS, TLS
- [ ] `Auth:SigningKeyPem` (P-256) and `Auth:OtpPepper` in a secret store, never in git
- [ ] SMTP: Namecheap Private Email configured (`docs/EMAIL.md`); `Email__Smtp__Password` in the secret store; SPF, DKIM, DMARC live on authic.org
- [ ] Database backups + restore test; audit chain verification job
- [ ] Rate limits behind the real proxy (forwarded client IP configured)
- [ ] Monitoring, alerting, log retention; incident process

## EU Digital Identity Wallet (docs/EU_WALLET.md)
- [ ] Wallet Kit packages resolve and build (Xcode 26.4+; Wallet Kit 1.1.1 needs Swift 6.3.3); `Package.resolved` committed; `SBOM.md` matches it
- [ ] Add, offer and share tested against issuer.eudiw.dev / verifier.eudiw.dev on a real iPhone
- [ ] Certified wallet provider and production trust lists instead of the EU test services; `statusTrustPolicy` to `.enforce`
- [x] Open-source licences screen (Profile → About). After a package update: `tools/collect_licenses.py`

## Secure Browser (docs/SECURE_BROWSER.md)
- [ ] Each government site signs in correctly on a real iPhone with the content rules on; any extra domain added only after review

## Encryption (docs/ENCRYPTION.md)
- [ ] `AUTHENTICPinnedKeys` for api.authic.org filled with the current and an offline backup pin; tested with mitmproxy (connection must fail)
- [ ] `com.apple.developer.default-data-protection` = Complete in the app's entitlements
- [ ] Production database connection with `SSL Mode=VerifyFull`; disk and backup encryption on
- [ ] `UserData:FieldKeys` (32 random bytes each) and `UserData:ActiveFieldKey` in the secret store, with a backup of the keys (losing them makes names and dates of birth unreadable)

## User data (docs/PRIVACY.md)
- [ ] Retention periods decided per record type (audit log, consents, approvals, verification outcomes) and a purge job built for them
- [ ] `policyVersion` values sent by the app match the published privacy policy
- [ ] iOS screens for profile, export and account deletion (written) tested on a real iPhone; consent choices need the published privacy policy first (`policyVersion`)

## App Store
- [ ] Apple team, bundle ID decision, publisher name
- [ ] Official logo symbol and final app icon
- [ ] Privacy policy and nutrition labels (email, device info, IP in security log)
- [ ] Passkeys (docs/PASSKEYS.md): Associated Domains `webcredentials:authic.org` on the paid team; AASA file live on authic.org; create + sign in tested on a real iPhone; recovery flow decided
- [ ] Terms of Use and Privacy Policy published at authic.org/terms and authic.org/privacy (linked from the welcome screen)
- [ ] DPIA before any identity-document or biometric processing
