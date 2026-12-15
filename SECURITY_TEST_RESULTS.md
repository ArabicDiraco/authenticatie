# Security test results

## Run of 2026-12-15

**Scope:** repository `arabicdiraco/authenticatie` (branch `claude/sweet-curie-y4iydd`) and the API
running locally on 127.0.0.1:5097 (HTTP) and 127.0.0.1:5443 (HTTPS, development certificate),
PostgreSQL 16 with synthetic data. **Not in scope:** any deployed system, the iOS app binary,
real devices, cloud accounts.

**Who:** automated tools run by a Claude Code session; the triage below was done in that session.
This is **not** an independent penetration test and is no certification.

| Tool | Target | Result |
|---|---|---|
| Gitleaks, TruffleHog | Git history | 5 hits, all false positives (test fixtures, a dev hash, a placeholder). The logo.dev secret key was never committed |
| Semgrep | Source (C#, Swift, JS) | 25 hits: 1 real (AUTH-2026-004, fixed), rest false positives |
| Trivy | .NET dependencies | 0 known vulnerabilities |
| dotnet `--vulnerable` | NuGet | 0 vulnerable packages |
| Nmap | localhost | API ports and PostgreSQL only (local) |
| Nuclei | Local API | Missing security headers (AUTH-2026-001, fixed); dev certificate notes |
| ffuf | Local API | No unexpected endpoints; found the production OpenAPI exposure by review (AUTH-2026-003, fixed) |
| sqlmap | Sign-in endpoints | Not injectable (rate limiting answered part of the requests with 429) |
| Wapiti | Local API | 0 findings |
| OWASP ZAP API scan | Local API (OpenAPI) | Before: 2 warnings (AUTH-2026-002). After fixes: 0 warnings, 114 passed |
| testssl.sh | Local TLS | TLS 1.2/1.3 only; dev certificate; LUCKY13 note (AUTH-2026-005) |
| Backend tests | API + PostgreSQL | 102 passed, 0 failed (6 new security regression tests) |

Release gate (`security/tools/aggregate.py`): 121 scanner findings, **0 untriaged critical/high**.
Summary: `security/results/SUMMARY-2026-12-15.md`.

## Limits of this run

- Scanners find known patterns; they don't prove the absence of vulnerabilities.
- Business-logic tests (BOLA, token replay, passkey ticket abuse, approval binding) are the
  integration tests in `server/tests`, not the scanners.
- No iOS testing (no Mac, no device): MobSF, Frida, Objection, Ghidra not run.
- OSV and Grype databases and the out-of-band (OAST) checks were unreachable from this container.
