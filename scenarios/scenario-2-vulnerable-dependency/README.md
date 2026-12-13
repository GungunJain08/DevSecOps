# Scenario 2: Vulnerable Dependency (BLOCKED)

## Objective
Demonstrate Software Composition Analysis (SCA) blocking a deployment when an application introduces a Node.js package with known HIGH or CRITICAL CVEs.

## How to Run in Your Live Pipeline
1. Navigate to `application/` and install a known vulnerable package version (for example, `lodash@4.17.15` or `minimist@1.2.5`):
   ```bash
   cd application
   npm install lodash@4.17.15 --save
   cd ..
   ```
2. Commit and push to the tracked branch:
   ```bash
   git add application/package.json application/package-lock.json
   git commit -m "test: introduce vulnerable lodash 4.17.15 dependency"
   git push origin main
   ```

## Expected Pipeline Behavior
- **Security_Scan**:
  - `npm audit --json` detects **CRITICAL / HIGH** prototype pollution advisories in `lodash@4.17.15`.
  - `scripts/evaluate_security_gate.py` compares `metadata.vulnerabilities.critical` and `metadata.vulnerabilities.high` against `security/gate-policy.json` (`maxCriticalAllowed: 0`, `maxHighAllowed: 0`).
  - Gate outputs `[BLOCKED] npm_audit` and exits with code `1`.
- **Result**: Pipeline halts at `Security_Scan`; no Docker image is built or pushed to ECR.

## Cleanup After Demo
```bash
cd application && npm uninstall lodash && cd ..
git add application/package.json application/package-lock.json
git commit -m "fix: remove vulnerable lodash dependency"
git push origin main
```
