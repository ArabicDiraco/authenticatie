#!/usr/bin/env python3
"""
Merge scanner output into one findings list for AUTHENTIC.

Reads whatever is present in a results folder:
  gitleaks.json, trufflehog.jsonl, semgrep.json, trivy.json, nuclei.jsonl, zap.json, testssl.json

For every finding: tool, rule, title, severity, location, fingerprint (stable, for deduplication),
and the triage decision from security/triage.json (false_positive / accepted_risk / fixed, with
a reason and reviewer). Writes findings.json and SUMMARY.md to the results folder.

Exit code 1 when a critical or high finding has no triage decision: the release gate.
Scanner results are leads, not proof: only manually verified findings go to VULNERABILITY_REGISTER.md.
"""
import hashlib
import json
import sys
from pathlib import Path

ORDER = ["critical", "high", "medium", "low", "info"]


def fp(*parts) -> str:
    return hashlib.sha256("|".join(str(p) for p in parts).encode()).hexdigest()[:16]


def finding(tool, rule, title, severity, location, detail=""):
    severity = severity.lower() if severity.lower() in ORDER else "info"
    return {"tool": tool, "rule": rule, "title": title, "severity": severity,
            "location": location, "detail": detail[:300], "fingerprint": fp(tool, rule, location)}


def load_json(path):
    return json.loads(path.read_text()) if path.exists() and path.stat().st_size else None


def load_jsonl(path):
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines() if line.strip()]


def gitleaks(d):
    for f in d or []:
        yield finding("gitleaks", f["RuleID"], "Possible secret in git history", "high",
                      f"{f['File']}:{f['StartLine']}@{f.get('Commit', '')[:8]}")


def trufflehog(rows):
    for r in rows:
        git = r.get("SourceMetadata", {}).get("Data", {}).get("Git", {})
        yield finding("trufflehog", r.get("DetectorName", "?"), "Possible credential",
                      "critical" if r.get("Verified") else "high",
                      f"{git.get('file')}:{git.get('line')}")


def semgrep(d):
    sev = {"ERROR": "high", "WARNING": "medium", "INFO": "low"}
    for r in (d or {}).get("results", []):
        yield finding("semgrep", r["check_id"].split(".")[-1], r["extra"].get("message", "")[:120],
                      sev.get(r["extra"].get("severity"), "info"), f"{r['path']}:{r['start']['line']}")


def trivy(d):
    for res in (d or {}).get("Results", []):
        for v in res.get("Vulnerabilities") or []:
            yield finding("trivy", v["VulnerabilityID"], f"{v['PkgName']} {v['InstalledVersion']}",
                          v.get("Severity", "info"), res["Target"], f"fixed in {v.get('FixedVersion')}")
        for m in res.get("Misconfigurations") or []:
            yield finding("trivy", m["ID"], m["Title"], m.get("Severity", "info"), res["Target"])
        for s in res.get("Secrets") or []:
            yield finding("trivy", s["RuleID"], "Secret", "high", f"{res['Target']}:{s.get('StartLine')}")


def nuclei(rows):
    for r in rows:
        yield finding("nuclei", r["template-id"], r["info"].get("name", ""), r["info"].get("severity", "info"),
                      r.get("matched-at", r.get("host", "")), r.get("matcher-name", ""))


def zap(d):
    risk = {"3": "high", "2": "medium", "1": "low", "0": "info"}
    for site in (d or {}).get("site", []):
        for a in site.get("alerts", []):
            for i in a.get("instances", []):
                yield finding("zap", a.get("pluginid"), a.get("alert"), risk.get(str(a.get("riskcode")), "info"),
                              f"{i.get('method')} {i.get('uri')}", i.get("evidence", ""))


def testssl(d):
    for f in d or []:
        sev = f.get("severity", "").lower()
        if sev in ("critical", "high", "medium", "low"):
            yield finding("testssl", f["id"], f.get("finding", "")[:120], sev, f.get("ip", ""))


PARSERS = [
    ("gitleaks.json", load_json, gitleaks), ("trufflehog.jsonl", load_jsonl, trufflehog),
    ("semgrep.json", load_json, semgrep), ("trivy.json", load_json, trivy),
    ("nuclei.jsonl", load_jsonl, nuclei), ("zap.json", load_json, zap), ("testssl.json", load_json, testssl),
]


def aggregate(results: Path, triage: dict):
    seen, findings = set(), []
    for name, loader, parser in PARSERS:
        for f in parser(loader(results / name)):
            if f["fingerprint"] in seen:
                continue
            seen.add(f["fingerprint"])
            decision = triage.get(f["fingerprint"])
            f["triage"] = decision or {"status": "untriaged"}
            findings.append(f)
    findings.sort(key=lambda f: (ORDER.index(f["severity"]), f["tool"], f["location"]))
    return findings


def summary(findings, sources):
    lines = ["# Scanner results (automated, not manually verified)", "",
             f"Sources: {', '.join(sources) or 'none'}", "",
             "| Severity | Untriaged | False positive | Accepted | Fixed |", "|---|---|---|---|---|"]
    for sev in ORDER:
        group = [f for f in findings if f["severity"] == sev]
        count = lambda s: sum(1 for f in group if f["triage"]["status"] == s)
        lines.append(f"| {sev} | {count('untriaged')} | {count('false_positive')} | {count('accepted_risk')} | {count('fixed')} |")
    lines += ["", "| Severity | Tool | Rule | Location | Triage |", "|---|---|---|---|---|"]
    for f in findings:
        if f["severity"] != "info":
            t = f["triage"]
            lines.append(f"| {f['severity']} | {f['tool']} | `{f['rule']}` | `{f['location']}` | {t['status']}"
                         + (f": {t.get('reason', '')}" if t.get("reason") else "") + " |")
    return "\n".join(lines) + "\n"


def main(argv):
    results = Path(argv[0] if argv else Path(__file__).resolve().parent.parent / "results")
    triage_path = Path(__file__).resolve().parent.parent / "triage.json"
    triage = json.loads(triage_path.read_text()).get("decisions", {}) if triage_path.exists() else {}
    findings = aggregate(results, triage)
    sources = [n for n, _, _ in PARSERS if (results / n).exists()]
    (results / "findings.json").write_text(json.dumps(findings, indent=2))
    (results / "SUMMARY.md").write_text(summary(findings, sources))
    blocking = [f for f in findings if f["severity"] in ("critical", "high") and f["triage"]["status"] == "untriaged"]
    print(f"{len(findings)} findings from {len(sources)} tools; {len(blocking)} untriaged critical/high")
    for f in blocking:
        print(f"  BLOCKING {f['fingerprint']} {f['severity']} {f['tool']} {f['rule']} {f['location']}")
    return 1 if blocking else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
