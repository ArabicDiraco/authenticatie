# Security integrations

Status of every security tool requested for AUTHENTIC (2026-12-15). "Run" means it ran in this
repository's cloud container against the code or the **local** API; nothing was run against
authic.org, diraco.com or any other external system (not in `security/scope.json`).

Licences: these tools are **used**, not shipped inside AUTHENTIC, so copyleft licences (GPL/AGPL)
don't reach the app. Re-check a licence before building a tool into a product or a paid service.

## Code, secrets, dependencies

| Tool | Version | Licence | Status | Notes |
|---|---|---|---|---|
| Gitleaks | 8.30.1 | MIT | **Run** + CI | 4 hits, all reviewed false positives (`.gitleaksignore`) |
| TruffleHog | main 9a53ef5 | AGPL-3.0 | **Run** | 1 unverified hit, false positive (README placeholder) |
| Semgrep | 1.189.0 | Engine LGPL-2.1; rules: Semgrep Rules License v1.0 (internal use allowed, not for a competing product) | **Run** + CI | C#, JS, Swift, secrets rules; findings triaged |
| CodeQL | — | GitHub CodeQL terms: free for public/open-source code; private commercial code needs GitHub Advanced Security (paid) | **Not run** | Owner decision (cost). CI job prepared, commented out |
| Trivy | 0.77.0 | Apache-2.0 | **Run** + CI | 0 known vulnerabilities in the backend packages |
| Grype | 0.122.1 | Apache-2.0 | Installed, not run | Its database host is blocked in this container; works in CI |
| OSV-Scanner | 2.7.1 | Apache-2.0 | Installed + CI | api.osv.dev blocked in this container |
| `dotnet list package --vulnerable` | .NET 8 SDK | MIT | **Run** + CI | No vulnerable packages |
| Checkov | 3.4.15 | Apache-2.0 | Installed | No infrastructure-as-code in the repo yet; run when Docker/Terraform files exist |

## API and web (local API only)

| Tool | Version | Licence | Status | Notes |
|---|---|---|---|---|
| OWASP ZAP | stable (Docker) | Apache-2.0 | **Run** + CI | OpenAPI-driven API scan: 2 warnings → fixed; rerun 0 warnings, 114 passed |
| Nuclei | 3.11.1 (templates f886b60) | MIT | **Run** + CI | Non-intrusive tags; missing headers → fixed |
| ffuf | 2.3.0 | MIT | **Run** | No hidden endpoints; protected routes answer 401 |
| sqlmap | 1.10.12 | GPL-2.0 | **Run** | Sign-in endpoints not injectable; all raw SQL is parameterised |
| Wapiti | 3.3.7 | GPL-2.0 | **Run** | 0 findings (little to crawl on a JSON API) |
| testssl.sh | 3.3dev (2026-12-15) | GPL-2.0 | **Run** (local TLS) | Local dev certificate only; production TLS must be tested on the real host |
| Nmap | 7.94 | Nmap Public Source License | **Run** (localhost) | Only the expected ports |
| mitmproxy | — | MIT | Not run | Needs the app on a phone |
| Metasploit | — | BSD-3 | Not run | Only for authorised exploit validation by a pentester; nothing exploitable to validate |
| OWASP Amass | — | Apache-2.0 | Not run | Attack-surface discovery of authic.org needs the owner's written authorisation |
| Nikto | — | GPL-2.0 | Not run | ZAP + Nuclei cover the same checks for a JSON API |
| Burp Suite | — | Commercial | Not used | Reports can be imported later |

## iOS app

| Tool | Licence | Status | Notes |
|---|---|---|---|
| OWASP MASTG / MASVS | CC BY-SA 4.0 | Used as the test plan | `SECURITY_TEST_PLAN.md` maps each MASVS control |
| MobSF | GPL-3.0 | Not run | Needs an `.ipa` built in Xcode |
| Frida | wxWindows Library Licence 3.1 | Not run | Needs an iPhone (jailbroken, or a debug build with the Frida gadget) |
| Objection | GPL-3.0 | Not run | Built on Frida; same requirement |
| Ghidra | Apache-2.0 | Not run | Needs the compiled binary |
| JADX | Apache-2.0 | Not applicable | Android only; AUTHENTIC has no Android app |
| Needle | BSD | Not used | Archived, unmaintained, made for old iOS versions |
| idb (dmayer) | — | Not used | Archived; Frida/Objection replace it |

## Infrastructure and monitoring (needs deployed servers or a cloud account)

| Tool | Licence | Status |
|---|---|---|
| Greenbone / OpenVAS | AGPL-3.0 / GPL-2.0 | Needs hosting and authorised targets |
| Prowler | Apache-2.0 | Needs read-only AWS credentials from the owner |
| ScoutSuite | GPL-2.0 | Same |
| Wazuh | GPL-2.0 | Needs a server; the API's audit log is ready to ship to it |
| Suricata | GPL-2.0 | Needs network placement |
| Zeek | BSD-3 | Same |
| Falco | Apache-2.0 | Needs the container runtime host |
| DefectDojo | BSD-3 | Needs a server; `security/results/*/findings.json` can be imported |

## Not reachable from this container (proxy)

api.osv.dev, grype.anchore.io, semgrep.dev (rules taken from github.com/semgrep/semgrep-rules instead),
api.pdtm.sh (Nuclei templates taken from GitHub), the interactsh/OAST hosts (out-of-band checks
skipped), ghcr.io blob storage (ZAP taken from Docker Hub). CI on GitHub has normal network access.
