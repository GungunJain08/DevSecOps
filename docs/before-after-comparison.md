# Before vs. After Comparison — UC08 DevSecOps Pipeline

| Dimension | Before (Traditional / Vulnerable CI/CD) | After (UC08 Secured DevSecOps Pipeline) |
|---|---|---|
| **Source Code Security (SAST)** | No static analysis; dangerous functions like `subprocess(..., shell=True)` reach production | **Bandit** scans Python code on every commit and blocks `HIGH` severity findings |
| **Third-Party Dependencies (SCA)** | `npm install` pulls unvetted packages with known CVEs | **npm audit** enforces `maxCritical: 0, maxHigh: 0` policy gate before build |
| **Secrets in Git** | DB passwords or API keys committed in `.env` or source files | **Gitleaks** scans repository + custom MySQL/password rules; blocks any secret (`maxSecrets: 0`) |
| **Container Image Security** | Single-stage `node:14-buster` running as `root`, never scanned | Multi-stage `node:22-alpine` non-root container scanned by **Trivy** *before* ECR push |
| **Registry Assessment** | Passive ECR scanning without blocking deployment | **Amazon Inspector v2** + custom synchronous Python gate (`inspector_gate.py`) polls digest findings and blocks deploy |
| **Credential Management** | Plaintext DB passwords in environment variables or config files | **AWS Secrets Manager** stores credentials with **30-day automatic Lambda rotation**, injected into ECS at runtime |
| **Encryption at Rest** | Default AWS-managed encryption or unencrypted S3/logs | **Customer-Managed AWS KMS Key (CMK)** with automatic annual key rotation encrypts S3 artifacts, reports, ECR, Secrets Manager, CloudWatch Logs, and SNS |
| **IAM Permissions** | Over-privileged admin role shared across pipeline | **7 dedicated least-privilege IAM roles** isolated per CodePipeline/CodeBuild/ECS stage |
| **Observability & Alerting** | Manual log inspection after an incident | **CloudWatch Log Groups**, Metric Filters (`SecurityGateBlockedCount`), **CloudWatch Alarm**, SNS Alerts, and Security Dashboard |
| **Infrastructure Provisioning** | Manual console click-ops, non-reproducible | 100% reproducible modular **Terraform** (`kms`, `s3`, `ecr`, `secrets-manager`, `iam`, `ecs`, `codepipeline`) |
