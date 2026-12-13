# Scenario 1: Hardcoded Database Password (BLOCKED)

## Objective
Demonstrate that committing a hardcoded credential or insecure Python secret handling is immediately caught in Stage 2 (`Security_Scan`) by **Gitleaks** and **Bandit** before any Docker build or deployment occurs.

## How to Run in Your Live Pipeline
1. Create a demo branch:
   ```bash
   git checkout -b demo/scenario-1-secret
   ```
2. Temporarily replace `application/src/config/secrets.js` or `application/src/python/audit_helper.py` with the vulnerable snippet below (or copy from `vulnerable_snippet.txt`):
   - **In Node.js (`application/src/config/secrets.js`)**:
     ```js
     const DB_PASSWORD = "ProdMySQL_Password_2026!"; // triggers Gitleaks hardcoded-db-password-assignment
     ```
   - **In Python (`application/src/python/audit_helper.py`)**:
     ```python
     import subprocess
     DB_PASSWORD = "ProdMySQL_Password_2026!"
     subprocess.Popen("echo checking db", shell=True)  # triggers Bandit B602 (HIGH)
     ```
3. Commit and push to `main` (or your tracked pipeline branch):
   ```bash
   git add application/src/
   git commit -m "test: simulate hardcoded DB password"
   git push origin HEAD:main
   ```

## Expected Pipeline Behavior
- **Source**: Succeeds (GitHub webhook triggers CodePipeline).
- **Security_Scan**:
  - **Gitleaks** exits with code `1` (`hardcoded-db-password-assignment` detected).
  - **Bandit** flags `B602` (`subprocess_popen_with_shell_equals_true`, Severity: `HIGH`) and `B105` (`hardcoded_password_string`).
  - `scripts/evaluate_security_gate.py` prints `[BLOCKED] gitleaks` and `[BLOCKED] bandit` and exits `1`.
  - **CloudWatch Alarm** (`uc08-devsecops-security-gate-blocked`) transitions to `ALARM` and triggers SNS notification.
- **Build_And_Container_Scan / Inspector / Deploy**: **NEVER EXECUTED**.

## Cleanup After Demo
```bash
git checkout main
git reset --hard HEAD~1
git push --force-with-lease origin main
```
