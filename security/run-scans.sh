#!/usr/bin/env bash
# AUTHENTIC security scans. Static scans always; dynamic scans only for targets in scope.json.
#
#   security/run-scans.sh                      static: secrets, code, dependencies
#   security/run-scans.sh --dast URL           + dynamic scans of URL (must be in scope.json)
#
# Tools are taken from PATH (see SECURITY_INTEGRATIONS.md for installation). Missing tools are
# reported as SKIPPED, never as passed. Results go to security/results/<timestamp>/ and are merged
# by tools/aggregate.py, which exits 1 when a critical/high finding has no triage decision.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/security/results/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$OUT"
DAST=""
[[ "${1:-}" == "--dast" ]] && DAST="${2:?URL required}"
SEMGREP_RULES="${SEMGREP_RULES:-}"   # path to a checkout of github.com/semgrep/semgrep-rules, or empty to use the registry

have() { command -v "$1" >/dev/null 2>&1 || { echo "SKIPPED $1 (not installed)" | tee -a "$OUT/skipped.txt"; return 1; }; }
cd "$ROOT"

echo "== static scans -> $OUT"
have gitleaks && gitleaks git . --redact --report-format json --report-path "$OUT/gitleaks.json" >/dev/null 2>&1
have trufflehog && trufflehog git "file://$ROOT" --json --no-update > "$OUT/trufflehog.jsonl" 2>/dev/null
if have semgrep; then
  if [[ -n "$SEMGREP_RULES" ]]; then cfg=(--config "$SEMGREP_RULES/csharp" --config "$SEMGREP_RULES/javascript" --config "$SEMGREP_RULES/swift" --config "$SEMGREP_RULES/generic/secrets")
  else cfg=(--config p/csharp --config p/javascript --config p/secrets --config p/jwt); fi
  semgrep scan "${cfg[@]}" --metrics off --json -o "$OUT/semgrep.json" --exclude docs/preview --exclude bin --exclude obj --exclude node_modules . >/dev/null 2>&1
fi
if have trivy; then (cd server && dotnet restore -v q >/dev/null 2>&1); trivy fs --scanners vuln,misconfig,secret --format json -o "$OUT/trivy.json" . >/dev/null 2>&1; fi
have osv-scanner && osv-scanner scan source -r --format json . > "$OUT/osv.json" 2>/dev/null
have dotnet && (cd server && dotnet list src/Authentic.Api package --vulnerable --include-transitive > "$OUT/dotnet-vulnerable.txt" 2>&1)

if [[ -n "$DAST" ]]; then
  echo "== dynamic scans of $DAST"
  python3 "$ROOT/security/tools/scope.py" "$DAST" || exit 3
  intrusive=0; python3 "$ROOT/security/tools/scope.py" --intrusive "$DAST" >/dev/null 2>&1 && intrusive=1
  have nuclei && nuclei -u "$DAST" -tags exposure,misconfig,tech,cve,default-login,swagger,jwt,cors,headers,ssl,tls,config \
      -etags dos,fuzz,intrusive -rl 50 -silent -jsonl -o "$OUT/nuclei.jsonl" -nc -duc >/dev/null 2>&1
  if [[ "$DAST" == https://* ]] && [[ -x "${TESTSSL:-}" ]]; then
    "$TESTSSL" --quiet --color 0 --warnings batch -p -S -U --jsonfile "$OUT/testssl.json" "${DAST#https://}" >/dev/null 2>&1
  else echo "SKIPPED testssl (set TESTSSL=/path/to/testssl.sh, https targets only)" | tee -a "$OUT/skipped.txt"; fi
  if have docker; then
    python3 - "$ROOT/docs/api/openapi-v1.json" "$OUT/openapi.json" "$DAST" <<'PY'
import json,sys; d=json.load(open(sys.argv[1])); d['servers']=[{'url':sys.argv[3]}]; json.dump(d,open(sys.argv[2],'w'))
PY
    chmod 777 "$OUT"
    docker run --rm --network host -v "$OUT:/zap/wrk:rw" zaproxy/zap-stable zap-api-scan.py \
      -t /zap/wrk/openapi.json -f openapi -J zap.json -r zap.html -I >/dev/null 2>&1
  fi
  if [[ $intrusive == 1 ]] && have sqlmap; then
    sqlmap -u "$DAST/v1/auth/email/verify" --data '{"email":"a@example.com","code":"123456"}' \
      --headers "Content-Type: application/json" --batch --level 3 --risk 1 --ignore-code 400,401,410,429 \
      --output-dir "$OUT/sqlmap" > "$OUT/sqlmap.txt" 2>&1
  else echo "SKIPPED sqlmap (target not intrusive-approved or tool missing)" >> "$OUT/skipped.txt"; fi
fi

python3 "$ROOT/security/tools/aggregate.py" "$OUT"
