# Scenario 4: Secure End-to-End Deployment (PASSED)

## Objective
Demonstrate a clean, policy-compliant commit flowing through every DevSecOps stage, passing all security gates, and deploying to Amazon ECS Fargate with runtime credentials injected from AWS Secrets Manager and encrypted by AWS KMS.

## Verification Checklist
1. **No hardcoded secrets** in `application/` -> **Gitleaks PASSED (0 findings)**.
2. **Clean Python code** (`application/src/python/audit_helper.py`) -> **Bandit PASSED (0 HIGH findings)**.
3. **Clean Node.js dependencies** (`application/package.json`) -> **npm audit PASSED (0 HIGH/CRITICAL)**.
4. **Hardened multi-stage `node:22-alpine` non-root container** (`application/Dockerfile`) -> **Trivy PASSED (0 HIGH/CRITICAL)**.
5. **Synchronous ECR scan check** (`scripts/inspector_gate.py`) -> **Amazon Inspector Gate PASSED (ACTIVE coverage, 0 HIGH/CRITICAL)**.
6. **ECS Fargate deployment** -> Task Definition pulls `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD` from **AWS Secrets Manager** decrypted via **AWS KMS CMK**.

## Live Verification Commands
```bash
# 1. Check ECS service status
aws ecs describe-services --cluster uc08-devsecops-cluster --services uc08-devsecops-service --query 'services[0].{status:status,desired:desiredCount,running:runningCount,taskDefinition:taskDefinition}'

# 2. Verify encrypted security reports in S3
aws s3 ls s3://uc08-devsecops-security-reports-<ACCOUNT_ID>/executions/ --recursive

# 3. Verify Secrets Manager rotation is enabled
aws secretsmanager describe-secret --secret-id uc08-devsecops/mysql/credentials --query '{Name:Name,KmsKeyId:KmsKeyId,RotationEnabled:RotationEnabled}'
```
