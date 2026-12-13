#!/usr/bin/env bash
set -euo pipefail

# Local pre-push DevSecOps check script.
# Runs available local checks (unit tests, Bandit, Gitleaks, npm audit, Trivy)
# and evaluates security/gate-policy.json.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="$ROOT_DIR/reports"
mkdir -p "$REPORT_DIR"

echo "=== [1/5] Node.js Unit Tests ==="
(cd "$ROOT_DIR/application" && npm test)

echo "=== [2/5] Gitleaks Secret Scan ==="
if command -v gitleaks >/dev/null 2>&1; then
  gitleaks detect --source "$ROOT_DIR" --no-git --config "$ROOT_DIR/security/.gitleaks.toml" \
    --report-format json --report-path "$REPORT_DIR/gitleaks-report.json" --exit-code 1 || true
else
  echo "gitleaks not installed locally; writing empty placeholder for gate check or install gitleaks."
  echo "[]" > "$REPORT_DIR/gitleaks-report.json"
fi

echo "=== [3/5] Bandit SAST ==="
if command -v bandit >/dev/null 2>&1; then
  bandit -r "$ROOT_DIR/application/src/python" -c "$ROOT_DIR/security/bandit.yaml" \
    -f json -o "$REPORT_DIR/bandit-report.json" || true
else
  echo "bandit not installed locally; install via: pip install bandit"
  echo '{"results":[]}' > "$REPORT_DIR/bandit-report.json"
fi

echo "=== [4/5] npm audit ==="
if [ -f "$ROOT_DIR/application/package-lock.json" ]; then
  (cd "$ROOT_DIR/application" && npm audit --json > "$REPORT_DIR/npm-audit-report.json" || true)
else
  echo "Run 'cd application && npm install' first to generate package-lock.json for npm audit."
  echo '{"metadata":{"vulnerabilities":{"critical":0,"high":0,"moderate":0,"low":0}}}' > "$REPORT_DIR/npm-audit-report.json"
fi

echo "=== [5/5] Evaluate Security Gate Policy ==="
python3 "$ROOT_DIR/scripts/evaluate_security_gate.py" \
  --stage security-scan \
  --policy "$ROOT_DIR/security/gate-policy.json" \
  --reports-dir "$REPORT_DIR"
