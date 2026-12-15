# Security test plan

Every test runs only against targets in `security/scope.json`. Production testing needs written
authorisation from Arabic Diraco, a test window and synthetic test accounts.

## Automated (every pull request, `.github/workflows/security.yml`)

1. Backend tests incl. security regression tests.
2. Vulnerable NuGet packages.
3. Gitleaks, Semgrep, Trivy, OSV-Scanner.
4. API started in CI → Nuclei (non-intrusive), ZAP API scan, sqlmap.
5. Release gate: fail on any untriaged critical/high finding.

## API and identity logic (integration tests in `server/tests`)

| Area | Covered by | Status |
|---|---|---|
| Email code: brute force, expiry, single use, rate limits | `EmailSignInTests` | Automated |
| Refresh-token rotation and reuse detection | `SessionTests` | Automated |
| Session revocation and logout (per session) | `SessionTests`, `AccountSecurityTests` | Automated |
| Users can't see or change other users' data (BOLA) | `AccountSecurityTests`, `LoginApprovalTests` | Automated |
| Passkeys: wrong key, no user verification, counter replay, ticket burn, foreign origin | `PasskeyTests` | Automated |
| Push approval bound to request, device key and session; new-device payment delay | `LoginApprovalTests` | Automated |
| Production refuses development settings | `ProductionSafetyTests` | Automated |
| Security headers, malformed input, OpenAPI exposure | `SecurityHeaderTests` | Automated |
| Identity verification can't be marked verified by the client | `IdentityVerificationTests` | Automated |
| OAuth 2.0 / OIDC / PKCE | — | Not built yet (see ARCHITECTURE plan) |
| Account recovery | — | Not built yet |
| Liveness / face match | — | Needs a certified provider |

## iOS app (OWASP MASVS v2 / MASTG), on a real iPhone by the owner or a pentester

| MASVS | What to test | Tool |
|---|---|---|
| STORAGE-1/2 | Keychain items use `ThisDeviceOnly`; no secrets in files, logs, backups, screenshots | Objection, MobSF, device backup |
| CRYPTO-1/2 | Secure Enclave keys, CryptoKit only, no custom crypto | Ghidra, code review |
| AUTH-1/2/3 | Face ID bound to Keychain (not a boolean), step-up for approvals | Frida (hook LAContext), Objection |
| NETWORK-1/2 | TLS only, certificate pinning to api.authic.org | mitmproxy (must fail), testssl.sh |
| PLATFORM-1/2/3 | URL schemes (`authentic://`, wallet schemes) validate input; WebView limited to government sites | Frida, manual |
| CODE-1..4 | Dependencies current, no debug code in release | MobSF, SBOM |
| RESILIENCE-1..4 | Jailbreak/debugger detection (defence in depth only, never instead of server checks) | Frida, Objection |
| PRIVACY-1..4 | Minimal data, consent before biometrics, privacy labels | Manual |

## Infrastructure (after hosting is chosen and authorised)

Nmap and Greenbone of the public IPs, testssl.sh of api.authic.org and authic.org, Prowler/ScoutSuite
with read-only cloud credentials, Trivy on the container images, Checkov on infrastructure code.

## Independent penetration test

Before production: an external tester gets this plan, `scope.json`, test accounts and the API
docs; their report goes into `VULNERABILITY_REGISTER.md` with retest results.
