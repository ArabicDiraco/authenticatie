# Release checklist

Nothing below may be done without the owner's explicit approval where it costs money, publishes, or touches production.

## Build & test
- [ ] iOS builds in Xcode 16 without warnings that matter; `AuthenticatieTests` pass
- [ ] Manual test on a real iPhone: sign-in, refresh after 10 min, sign out, revoke from another device, QR scan, Face ID lock, dark mode, Dynamic Type, VoiceOver
- [ ] `dotnet test` green against PostgreSQL 16
- [ ] OWASP MASVS L2 + R checklist; external penetration test
- [ ] `dotnet list package --vulnerable` clean; `SBOM.md` current

## Backend production
- [ ] Hosting chosen and approved (cost) — `api.authic.org` DNS, TLS
- [ ] `Auth:SigningKeyPem` (P-256) and `Auth:OtpPepper` in a secret store, never in git
- [ ] SMTP provider; SPF, DKIM, DMARC on authic.org; sender `no-reply@authic.org`
- [ ] Database backups + restore test; audit chain verification job
- [ ] Rate limits behind the real proxy (forwarded client IP configured)
- [ ] Monitoring, alerting, log retention; incident process

## App Store
- [ ] Apple team, bundle ID decision, publisher name
- [ ] Official logo symbol and final app icon
- [ ] Privacy policy and nutrition labels (email, device info, IP in security log)
- [ ] Associated domains file on authic.org (when passkeys ship)
- [ ] DPIA before any identity-document or biometric processing
