# Security Scan Reports Directory

During AWS CodePipeline execution, each CodeBuild stage writes JSON reports here and uploads them to the KMS-encrypted S3 reports bucket (`s3://<project>-security-reports-<account_id>/executions/<build_id>/`):

| File | Produced By | Stage |
|---|---|---|
| `gitleaks-report.json` | Gitleaks secret scanner | `Security_Scan` |
| `bandit-report.json` | Bandit Python SAST | `Security_Scan` |
| `npm-audit-report.json` | `npm audit` SCA | `Security_Scan` |
| `gate-summary-security-scan.json` | `scripts/evaluate_security_gate.py` | `Security_Scan` |
| `trivy-report.json` | Trivy container scanner | `Build_And_Container_Scan` |
| `gate-summary-container-scan.json` | `scripts/evaluate_security_gate.py` | `Build_And_Container_Scan` |
| `inspector-report.json` | `scripts/inspector_gate.py` (Amazon Inspector v2) | `Inspector_Security_Gate` |
