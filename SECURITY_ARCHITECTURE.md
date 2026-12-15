# Security architecture (testing platform)

## What exists now

```
security/
  scope.json          authorised targets; dynamic scans refuse everything else
  run-scans.sh        runs the tools; missing tools are reported SKIPPED, never "passed"
  tools/scope.py      scope check (exact scheme, host and port)
  tools/aggregate.py  merges tool output → findings.json + SUMMARY.md, dedup by fingerprint,
                      applies triage.json, exit 1 on untriaged critical/high (release gate)
  triage.json         reviewed decisions with reasons (false_positive / accepted_risk / fixed)
  results/            raw output (local only, gitignored) and reviewed summaries
.github/workflows/security.yml   the same scans on every pull request and weekly
VULNERABILITY_REGISTER.md        manually verified findings (ID, CVSS, CWE, status, retest)
```

Principles: scanner output is a lead, not a finding, until a person verifies it; scans run only
against approved targets; no destructive tests; no production data; raw evidence isn't committed.

## Planned (not built yet)

The full platform from the brief (pentest projects, tester authorisation records, evidence
uploads, assignment, retest workflow, dashboard, PDF reports) is a separate product. Recommended:

1. **DefectDojo** (BSD-3, self-hosted) as the vulnerability database and pentest project tracker:
   it already has engagements, scope, deduplication, SLA, retests and reports, and imports
   Gitleaks, Semgrep, Trivy, ZAP, Nuclei and testssl output. Building that ourselves would
   duplicate a mature tool.
2. Scanners in isolated, short-lived containers (CI runners or a dedicated worker) with no
   production credentials.
3. Wazuh for monitoring once the API is hosted; the API's hash-chained audit log feeds it.
4. A small AUTHENTIC admin page later that shows DefectDojo's status (read-only), behind admin
   RBAC and MFA.

This needs hosting and therefore an owner decision (cost).
