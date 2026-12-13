# UC08 DevSecOps Pipeline — Complete System Documentation & Viva Guide

> **Project:** Automated DevSecOps CI/CD Security Pipeline on AWS  
> **Pipeline:** `uc08-devsecops-pipeline` (5 Stages, 4 Automated Security Gates)  
> **Infrastructure as Code:** Terraform (`terraform/`) — 13 AWS Services, 59 Managed Resources  
> **Application:** Node.js + Express (`application/`) with AWS Secrets Manager Integration  

---

## Table of Contents
1. [Why We Need This System (Problem Statement)](#1-why-we-need-this-system-problem-statement)
2. [End-to-End System Architecture](#2-end-to-end-system-architecture)
3. [All 13 AWS Services — What, Why, and How](#3-all-13-aws-services--what-why-and-how)
4. [Security Scanners & Policy Gates — What, Why, and How](#4-security-scanners--policy-gates--what-why-and-how)
5. [Basics: AWS, Terraform, Docker & DevSecOps](#5-basics-aws-terraform-docker--devsecops)
6. [What Other Options Exist (Alternatives Comparison)](#6-what-other-options-exist-alternatives-comparison)
7. [Why This Architecture Is Better](#7-why-this-architecture-is-better)
8. [Where This System Is Useful (Real-World Use Cases)](#8-where-this-system-is-useful-real-world-use-cases)
9. [What Else Can We Add (Future Enhancements)](#9-what-else-can-we-add-future-enhancements)
10. [Viva Questions & Model Answers](#10-viva-questions--model-answers)

---

## 1. Why We Need This System (Problem Statement)

Traditional CI/CD pipelines focus purely on **speed of delivery** (Build → Test → Deploy). Security is often treated as an afterthought—checked manually right before release or only after an incident in production. This creates critical risks:
- **Hardcoded secrets** (API keys, database passwords) accidentally committed to Git.
- **Vulnerable third-party dependencies** (`npm` / `pip` packages with known CVEs) shipped into production.
- **Insecure container images** running as `root` with unpatched OS packages or build tools (`npm`, C headers) left inside the runtime container.
- **Blind deployments** where images are pushed to a registry without verifying post-push cloud vulnerability scans.

**DevSecOps ("Shift-Left Security")** solves this by embedding automated, policy-enforced security gates directly into every stage of the CI/CD pipeline. If any gate fails the threshold defined in [`security/gate-policy.json`](../security/gate-policy.json), the pipeline **blocks deployment automatically**, encrypts the evidence report in S3, and alerts operators via CloudWatch + SNS.

---

## 2. End-to-End System Architecture

```
GitHub Push (main)
   │
   ▼ [1. Source Stage] — AWS CodeConnections (Webhook)
   │
   ▼ [2. Security_Scan Stage] — AWS CodeBuild (buildspec/security-scan.yml)
   │     ├── Unit Tests (node --test tests/app.test.js)
   │     ├── Gitleaks (Secret Detection)          ──► maxSecretsAllowed: 0
   │     ├── Bandit (Python SAST)                 ──► maxHighAllowed: 0, maxMediumAllowed: 5
   │     └── npm audit (Node.js SCA)              ──► maxCriticalAllowed: 0, maxHighAllowed: 0
   │     └── Gate Evaluator: scripts/evaluate_security_gate.py (--stage security-scan)
   │
   ▼ [3. Build_And_Container_Scan Stage] — AWS CodeBuild (buildspec/build.yml)
   │     ├── Multi-stage Docker Build (application/Dockerfile, node:26-alpine3.23)
   │     ├── Trivy Container Scan (local image BEFORE ECR push)
   │     ├── Gate Evaluator: scripts/evaluate_security_gate.py (--stage container-scan)
   │     └── Push approved image to Amazon ECR (uc08-devsecops-app)
   │
   ▼ [4. Inspector_Security_Gate Stage] — AWS CodeBuild (buildspec/inspector-gate.yml)
   │     └── Synchronous Poll: scripts/inspector_gate.py
   │         ├── Checks Amazon Inspector v2 coverage for exact image sha256 digest
   │         └── Blocks if CRITICAL > 0 or HIGH > 0
   │
   ▼ [5. Deploy Stage] — AWS CodeBuild (buildspec/deploy.yml)
         ├── Verifies inspector-gate-passed.flag
         ├── Registers new ECS Task Definition with exact ECR image URI
         └── Updates ECS Fargate Service (uc08-devsecops-service)
```

**Cross-Cutting Security & Observability:**
- **AWS KMS CMK** encrypts S3 pipeline artifacts, S3 security reports, Secrets Manager values, and SNS alerts.
- **AWS Secrets Manager + Lambda** stores DB credentials and supports automatic rotation; ECS injects them as environment variables at container startup.
- **Amazon CloudWatch + SNS** tracks `BLOCKED` gate events via metric filters and triggers alarms/alerts.

---

## 3. All 13 AWS Services — What, Why, and How

| # | AWS Service | Resource Count | What It Is | Why We Use It | How We Use It in This Project |
|---|---|---:|---|---|---|
| 1 | **AWS CodeConnections** | 1 | Managed Git provider integration | Securely connects GitHub to AWS without storing personal access tokens in Terraform or CodePipeline. | `aws_codestarconnections_connection.github` triggers `uc08-devsecops-pipeline` on pushes to `main`. |
| 2 | **AWS CodePipeline** | 1 | Managed CI/CD orchestrator | Coordinates sequential stages and passes immutable artifacts (`SourceOutput` → `BuildOutput` → `InspectorOutput`) between steps. | `aws_codepipeline.devsecops` (`uc08-devsecops-pipeline`) runs the 5 stages defined in `terraform/modules/codepipeline/main.tf`. |
| 3 | **AWS CodeBuild** | 4 | Serverless build/test compute | Eliminates maintaining Jenkins servers; scales to zero when idle and isolates each stage in a fresh container. | 4 projects: `security-scan`, `build`, `inspector-gate`, and `deploy`, each driven by its own `buildspec/*.yml`. |
| 4 | **Amazon ECR** | 3 | Private Docker container registry | Stores built images securely with IAM auth, KMS/AES encryption, lifecycle cleanup, and native Inspector integration. | `uc08-devsecops-app` stores tagged images (`<git-sha-12>` and `latest`) with Enhanced Scanning (`SCAN_ON_PUSH`). |
| 5 | **Amazon Inspector v2** | 1 | Automated vulnerability management | Provides AWS-native continuous/on-push scanning of ECR images (OS + language packages) as a second independent check after Trivy. | Enabled via `aws_inspector2_enabler.ecr`; queried synchronously by `scripts/inspector_gate.py` before deployment. |
| 6 | **Amazon ECS (Fargate) + SG** | 4 | Serverless container orchestrator | Runs Docker containers without managing EC2 instances, OS patching, or cluster scaling. | `uc08-devsecops-cluster` / `uc08-devsecops-service` runs `node src/server.js` on port `3000` (defaults to `desired_count = 0` for cost control). |
| 7 | **Amazon S3** | 10 | Object storage (2 buckets + configs) | Persists pipeline artifacts and immutable audit/scan reports for compliance and viva evidence. | `artifacts` bucket + `reports` bucket, both with public access blocked, versioning, lifecycle rules, and KMS encryption. |
| 8 | **AWS KMS** | 2 | Key Management Service (CMK) | Enforces customer-controlled encryption at rest with key rotation and scoped IAM key policies. | `pipeline_cmk` encrypts S3 buckets, Secrets Manager secrets, and SNS topics. |
| 9 | **AWS Secrets Manager** | 3 | Managed secrets vault | Prevents hardcoded DB credentials in source code, Dockerfiles, or ECS task definitions. | `uc08-devsecops/mysql/credentials` stores DB host/port/user/password; ECS injects them at container boot. |
| 10 | **AWS Lambda** | 2 | Serverless functions | Runs secret rotation logic on a schedule without any always-on compute cost. | `rotation` function + Secrets Manager invoke permission in `terraform/modules/secrets-manager/`. |
| 11 | **Amazon CloudWatch** | 10 | Logs, metrics, alarms, dashboards | Centralizes build/app logs and turns security gate blocks into measurable metrics and alerts. | 5 log groups, 3 `BLOCKED` metric filters, 1 alarm (`security_gate_blocked`), and `uc08-devsecops-security-dashboard`. |
| 12 | **Amazon SNS** | 1 | Pub/Sub notification service | Notifies security/DevOps teams immediately when a pipeline security gate blocks a build. | `uc08-devsecops-security-alerts` topic encrypted with KMS, subscribed to `alert_email` (when configured). |
| 13 | **AWS IAM** | 16 | Identity & Access Management | Enforces **least privilege**—each stage only gets permissions for its exact task. | 8 IAM roles + 8 scoped inline policies (e.g., `inspector-gate` is read-only on Inspector2/ECR; `deploy` only passes ECS task roles). |

*(Plus 1 Terraform `random_password.db_password` resource = **59 managed resources** total.)*

---

## 4. Security Scanners & Policy Gates — What, Why, and How

All thresholds are centrally controlled in [`security/gate-policy.json`](../security/gate-policy.json) and evaluated by [`scripts/evaluate_security_gate.py`](../scripts/evaluate_security_gate.py) and [`scripts/inspector_gate.py`](../scripts/inspector_gate.py).

| Tool | Category | What It Scans | Policy Threshold | Why & How |
|---|---|---|---|---|
| **Gitleaks** (`8.24.2`) | Secret Detection | Entire source repo (`security/.gitleaks.toml`) | `maxSecretsAllowed: 0` | Catches AWS keys, MySQL connection strings, and hardcoded `DB_PASSWORD` assignments before code is built. |
| **Bandit** | Python SAST | `application/src/python` (`security/bandit.yaml`) | `HIGH <= 0`, `MEDIUM <= 5` | Static analysis of Python code for insecure patterns (SQL injection, `eval`, hardcoded secrets, weak crypto). |
| **npm audit** | Node.js SCA | `application/package-lock.json` | `CRITICAL <= 0`, `HIGH <= 0` | Checks all direct and transitive npm dependencies against known CVE advisories. |
| **Trivy** (`0.77.0`) | Container Scan | Local Docker image (`security/trivy.yaml`) | `CRITICAL <= 0`, `HIGH <= 0` | Scans Alpine OS packages and Node.js packages **before** pushing to ECR so vulnerable images never enter the registry. |
| **Amazon Inspector v2** | Cloud Image Gate | Pushed ECR image (`sha256` digest) | `CRITICAL <= 0`, `HIGH <= 0` | Independent AWS-native scan after ECR push; blocks `Deploy` until scan finishes and passes thresholds. |

---

## 5. Basics: AWS, Terraform, Docker & DevSecOps

### AWS Fundamentals Used Here
- **Region (`us-east-1`):** Physical AWS data-center location where all resources live.
- **IAM Role & Policy:** Temporary credentials assumed by AWS services (like CodeBuild or ECS) with explicit `Allow` rules (least privilege).
- **KMS CMK (Customer Managed Key):** An encryption key you own and control, with automatic annual rotation enabled.
- **VPC, Subnets & Security Groups:** Virtual network (`default` VPC), public subnets for Fargate tasks, and a virtual firewall (`Security Group`) allowing inbound traffic only on port `3000`.

### Terraform (Infrastructure as Code) Basics
- **Declarative IaC:** You describe *what* infrastructure you want in `.tf` files, and Terraform figures out *how* to create/update/destroy it.
- **Core Workflow:**
  - `terraform init` — downloads AWS/random providers and initializes modules.
  - `terraform plan` — previews changes before touching AWS.
  - `terraform apply` — creates/updates resources and records them in `terraform.tfstate`.
  - `terraform destroy` — cleanly deletes all 59 resources to stop billing.
- **Modular Structure (`terraform/modules/`):** Separate reusable modules for `kms`, `s3`, `iam`, `ecr`, `ecs`, `secrets-manager`, and `codepipeline`.

### Docker & Container Hardening Basics
- **Multi-stage Build (`application/Dockerfile`):**
  1. **`builder` stage:** Installs production dependencies (`npm ci --omit=dev`).
  2. **`runtime` stage (`node:26-alpine3.23`):** Runs `apk upgrade --no-cache` (patches OS CVEs), removes `npm`/`npx`/`corepack` and `/usr/local/include` (removes unnecessary tools and C headers), creates a non-root user (`appuser`), and copies only `node_modules`, `package.json`, and `src/`.
- **Why this matters:** A smaller attack surface, no root execution, and zero package-manager CVEs in production.

---

## 6. What Other Options Exist (Alternatives Comparison)

| Layer | What We Used | Other Options | Trade-offs |
|---|---|---|---|
| **CI/CD Orchestration** | AWS CodePipeline + CodeBuild | GitHub Actions, GitLab CI, Jenkins | Jenkins requires managing EC2 servers and patching plugins. GitHub Actions is great, but CodePipeline + CodeBuild integrates natively with IAM roles, KMS, ECR, and Inspector without storing long-lived AWS keys in GitHub. |
| **Container Compute** | Amazon ECS (Fargate) | Amazon EKS (Kubernetes), AWS App Runner, EC2 | EKS has a ~$73/mo control-plane fee and steep operational complexity for a single microservice. ECS Fargate is serverless, has no control-plane fee, and scales to `0` (`$0/hr` when idle). |
| **IaC** | Terraform | AWS CloudFormation, AWS CDK, Pulumi | CloudFormation is AWS-only; Terraform is cloud-agnostic, widely used in industry, and has clean module syntax. |
| **Secrets Management** | AWS Secrets Manager + Lambda | HashiCorp Vault, AWS SSM Parameter Store | SSM Parameter Store is cheaper for static params, but Secrets Manager provides built-in automated rotation via Lambda and native ECS `secrets` injection. |
| **Container & Code Scanners** | Gitleaks, Bandit, npm audit, Trivy, Inspector v2 | Snyk, SonarQube, Checkmarx, Aqua Enterprise | Commercial tools (Snyk, Checkmarx) require paid licenses; our stack combines best-in-class open-source tools + AWS-native Inspector v2 at near-zero cost. |

---

## 7. Why This Architecture Is Better

1. **Zero Long-Lived Credentials:** CodeConnections + IAM Roles + Secrets Manager mean no AWS access keys in GitHub and no DB passwords in code or container images.
2. **Defense in Depth (Layered Gates):** Even if one scanner misses a vulnerability, another catches it—e.g., Trivy checks the local image before push, and Amazon Inspector v2 independently checks the exact `sha256` digest in ECR before deploy.
3. **Serverless & Ultra-Low Cost:** No NAT Gateway (~$32/mo saved), no idle RDS (~$15–30/mo saved), no ALB (~$16/mo saved), and `ecs_desired_count = 0` by default (~$0.05/day idle cost for KMS + Secrets Manager).
4. **Immutable Audit Trail:** Every scan produces JSON reports uploaded to a KMS-encrypted, versioned S3 bucket (`reports/executions/<build-id>/`) for compliance audits.
5. **Reproducible Infrastructure:** One `terraform apply` creates the entire 59-resource DevSecOps platform; one `terraform destroy` tears it down cleanly.

---

## 8. Where This System Is Useful (Real-World Use Cases)

- **FinTech & Banking:** Enforcing zero-secret commits, encrypted audit trails (KMS + S3), and strict CVE gates to satisfy PCI-DSS / SOC 2 requirements.
- **Healthcare / GovTech:** Preventing vulnerable containers and unpatched OS libraries from reaching HIPAA/FedRAMP-regulated workloads.
- **SaaS Startups:** Achieving enterprise-grade automated security without hiring a dedicated SecOps team or paying for expensive commercial security suites.
- **Microservices & API Teams:** Standardizing a reusable Terraform + buildspec template across dozens of Node.js/Python services.

---

## 9. What Else Can We Add (Future Enhancements)

1. **IaC Security Scanning (Checkov / tfsec / Trivy Config):** Scan `terraform/` in the `Security_Scan` stage to catch misconfigured S3 buckets or overly permissive security groups before `terraform apply`.
2. **DAST (Dynamic Application Security Testing):** Run **OWASP ZAP** against the running ECS container in a staging environment to test for runtime XSS, CSRF, and header misconfigurations.
3. **SBOM & Image Signing:** Generate a Software Bill of Materials (SBOM) with **Syft** and cryptographically sign ECR images with **Cosign / AWS Signer**, verifying signatures before ECS deployment.
4. **Production Networking & HTTPS:** Add an **Application Load Balancer (ALB)** + **AWS Certificate Manager (ACM)** TLS certificate + **AWS WAF**, and move ECS tasks into private subnets behind the ALB.
5. **ChatOps Notifications:** Forward SNS security alerts to Slack or Microsoft Teams via AWS Chatbot or a lightweight Lambda webhook.
6. **Runtime Threat Detection:** Enable **Amazon GuardDuty** for ECS/ECR runtime anomaly detection.

---

## 10. Viva Questions & Model Answers

### Q1. What is DevSecOps, and how is it different from traditional DevOps?
**Answer:** Traditional DevOps automates build, test, and deployment for speed, often leaving security checks for the end. DevSecOps shifts security left by embedding automated security scans (secrets, SAST, SCA, container, and cloud registry gates) into every pipeline stage so insecure code or images are automatically blocked before reaching production.

### Q2. Why do you use BOTH Trivy and Amazon Inspector v2? Isn't that redundant?
**Answer:** It provides **defense in depth**:
- **Trivy** runs *before* `docker push`, preventing known vulnerable images from even entering ECR.
- **Amazon Inspector v2** runs *after* `docker push` inside AWS, scanning the exact `sha256` digest using AWS's own vulnerability database (which can catch differences in binary/language-level detection, such as `nodejs/node` or bundled OpenSSL). Combining both ensures no blind spots.

### Q3. How are database credentials handled securely in this project?
**Answer:** Zero credentials exist in Git, Dockerfiles, or ECS task definitions. `terraform/modules/secrets-manager` generates a random password, stores it in **AWS Secrets Manager** encrypted with our **KMS CMK**, and configures a **Lambda** rotation function. At runtime, ECS uses the task execution role to inject those values (`DB_HOST`, `DB_PASSWORD`, etc.) directly into the container's environment.

### Q4. Explain the container hardening techniques used in `application/Dockerfile`.
**Answer:**
1. **Multi-stage build:** Separates `builder` (`npm ci --omit=dev`) from `runtime`.
2. **Minimal Alpine base (`node:26-alpine3.23`):** Small footprint and supported by Inspector2.
3. **OS patching (`apk upgrade --no-cache`):** Upgrades Alpine packages to patched versions at build time.
4. **Attack-surface reduction:** Removes `npm`, `npx`, `corepack`, and `/usr/local/include` (C headers) from the runtime image since production only runs `node src/server.js`.
5. **Non-root user (`USER appuser`):** Prevents container breakout/privilege escalation if the app is compromised.

### Q5. What happens when a security gate fails?
**Answer:** `scripts/evaluate_security_gate.py` (or `scripts/inspector_gate.py`) prints `BLOCKED` and exits with status `1`, halting CodePipeline immediately so the `Deploy` stage never executes. The `post_build` phase still uploads the JSON scan report to the KMS-encrypted S3 `reports` bucket, and CloudWatch Log Metric Filters (`BLOCKED`) increment a metric that triggers an SNS alert.

### Q6. Why did you commit `package-lock.json`?
**Answer:** `npm ci` (clean install) and `npm audit` require a lockfile (`package-lock.json`) to guarantee deterministic dependency versions and resolve the full dependency tree for vulnerability scanning.

### Q7. How did you keep AWS costs near zero while still using real AWS services?
**Answer:** We avoided always-on fixed-cost resources like NAT Gateways (~$32/mo), ALBs (~$16/mo), and idle RDS instances (~$15–30/mo), used serverless pay-per-use services (CodeBuild, Lambda, Fargate), and set `ecs_desired_count = 0` by default—making idle cost ~$0.05/day (KMS CMK + Secrets Manager).

### Q8. What real-world pipeline issues did you troubleshoot and solve?
**Answer:**
1. **Missing lockfile (`npm ci`):** Added `application/package-lock.json` for deterministic installs and `npm audit`.
2. **Gitleaks false positive:** Updated `application/tests/app.test.js` so dummy test values don't match the `DB_PASSWORD` secret regex without disabling the rule.
3. **YAML parsing in `build.yml`:** Quoted `echo "Target image URI: ${IMAGE_URI}"` because `: ` in an unquoted YAML scalar is parsed as a mapping.
4. **Artifact handoff:** Included `buildspec/**/*` in `build.yml` and `inspector-gate.yml` `artifacts.files` so downstream stages find their buildspecs.
5. **Inspector2 `SCAN_ON_PUSH` & CVEs:** Fixed `inspector_gate.py` (removed empty `ecrImageTags: []`, matched `resourceId` digest, handled `SCAN_FREQUENCY_SCAN_ON_PUSH` + `lastScannedAt`) and upgraded the runtime image to `node:26-alpine3.23` with `apk upgrade --no-cache` and `/usr/local/include` removed.

### Q9. How does Terraform ensure least privilege in IAM?
**Answer:** Each component has its own dedicated IAM role and inline policy in `terraform/modules/iam/main.tf`—for example, `uc08-devsecops-cb-inspector-gate-role` only has read-only `inspector2:ListFindings`, `inspector2:ListCoverage`, and `ecr:DescribeImages`, while `uc08-devsecops-cb-deploy-role` can only update ECS services and pass the two ECS task roles.

---

## 11. Evaluation Rubric Alignment (Complete Reference)

### 11.1 AWS Well-Architected Framework (6-Pillar Mapping)
| Pillar | How This Architecture Implements It |
|---|---|
| **Operational Excellence** | 100% Terraform IaC (`terraform/`); automated 5-stage CodePipeline; centralized CloudWatch logs, dashboard (`uc08-devsecops-security-dashboard`), and SNS alerts; scripted rollback ([`scripts/rollback_ecs.sh`](../scripts/rollback_ecs.sh)). |
| **Security** | Least-privilege IAM (8 scoped roles), KMS CMK encryption at rest, Secrets Manager + Lambda rotation, 5 automated security gates (Gitleaks, Bandit, `npm audit`, Trivy, Amazon Inspector v2), non-root hardened container, and port-scoped Security Group (`3000`). |
| **Reliability** | Multi-AZ default VPC subnets for Fargate task placement, ECS service health checks (`HEALTHCHECK` in `Dockerfile`), immutable `<git-sha-12>` ECR image tags, and instant revision rollback (`uc08-devsecops-task:<rev>`). |
| **Performance Efficiency** | Serverless compute (CodeBuild, Lambda, ECS Fargate) scales automatically without capacity planning; lightweight Alpine Node.js 26 container starts in seconds. |
| **Cost Optimization** | Zero idle NAT Gateway (~$32/mo saved), zero idle ALB (~$16/mo saved), zero idle RDS (~$15–30/mo saved), `ecs_desired_count = 0` default (~$0.05/day idle), and ECR/S3 lifecycle policies. |
| **Sustainability** | Serverless execution (CodeBuild, Lambda, Fargate scaled to `0` when idle) eliminates idle EC2 compute and minimizes energy footprint. |

### 11.2 Network Topology, Availability Zones & HA Justification
- **VPC & Multi-AZ Subnets:** ECS Fargate (`uc08-devsecops-service`) deploys into all subnets of the default VPC (`data.aws_subnets.default` in `terraform/modules/ecs/main.tf`), spanning multiple Availability Zones (`us-east-1a`..`us-east-1f`) for AZ-level resilience.
- **Security Group (`uc08-devsecops-ecs-sg`):** Allows inbound TCP only on application port `3000` (`0.0.0.0/0` for direct demo access without an ALB) and unrestricted outbound for AWS Secrets Manager / CloudWatch API calls.
- **Scalability:** `ecs_desired_count` is parameterized (`0` in [`terraform/environments/dev.tfvars`](../terraform/environments/dev.tfvars) for cost-saving demo mode; `2` across multiple AZs in [`terraform/environments/prod.tfvars`](../terraform/environments/prod.tfvars) for production HA).

### 11.3 IaC State Management & Environment Parity
- **Modular Structure:** 7 reusable modules (`kms`, `s3`, `iam`, `ecr`, `ecs`, `secrets-manager`, `codepipeline`).
- **Environment Parity:** Environment-specific variable files in [`terraform/environments/dev.tfvars`](../terraform/environments/dev.tfvars) and [`terraform/environments/prod.tfvars`](../terraform/environments/prod.tfvars) (`terraform apply -var-file=environments/dev.tfvars`).
- **Remote State:** [`terraform/backend.tf.example`](../terraform/backend.tf.example) provides the S3 encrypted remote backend with native state locking (`use_lockfile = true`) for team/CI use.

### 11.4 Deployment Strategy & Rollback Mechanism
- **Deployment Strategy:** Rolling update on Amazon ECS Fargate (`buildspec/deploy.yml`) registering a new immutable Task Definition revision pinned to the exact `<git-sha-12>` ECR image URI that passed Trivy and Inspector v2.
- **Rollback Option A (ECS Instant Rollback):** Run [`scripts/rollback_ecs.sh`](../scripts/rollback_ecs.sh) to revert `uc08-devsecops-service` to the previous verified Task Definition revision (`N-1`) and wait for service stability:
  ```bash
  ./scripts/rollback_ecs.sh uc08-devsecops-cluster uc08-devsecops-service
  ```
- **Rollback Option B (GitOps Pipeline Rollback):** Run `git revert <commit> && git push` so CodePipeline re-validates all 5 security gates and deploys the reverted commit.

### 11.5 Encryption at Rest & In Transit
- **At Rest:** Customer Managed KMS Key (`pipeline_cmk`) encrypts S3 pipeline artifacts, S3 security reports, Secrets Manager DB credentials, and SNS security alerts. ECR uses AES-256/KMS encryption.
- **In Transit:** All AWS control-plane and data-plane calls (CodeConnections GitHub webhook, S3 uploads, Secrets Manager, Inspector2, ECR pulls) use **TLS 1.2+**. For cost optimization, the demo Fargate task serves HTTP on port `3000` directly; in production, placing an **ALB + ACM TLS certificate** in front of private-subnet Fargate tasks provides end-to-end HTTPS termination.

### 11.6 Itemized AWS Cost Estimate (us-east-1)
| Service | Idle Demo Mode (`desired_count=0`) | Active Demo (`desired_count=1`, ~2 hrs) | Production (`prod.tfvars`, `desired_count=2` 24/7) |
|---|---:|---:|---:|
| **AWS KMS (1 CMK)** | ~$1.00/mo (~$0.033/day) | ~$1.00/mo | ~$1.00/mo |
| **AWS Secrets Manager (1 secret)** | ~$0.40/mo (~$0.013/day) | ~$0.40/mo | ~$0.40/mo |
| **Amazon ECS Fargate (0.25 vCPU, 0.5 GB)** | **$0.00** | ~$0.025 (2 hrs) | ~$18.00/mo (2 tasks) |
| **AWS CodePipeline (V1/V2)** | ~$0.00–$1.00/mo | ~$0.002/execution | ~$1.00/mo |
| **AWS CodeBuild (`BUILD_GENERAL1_SMALL`)** | **$0.00** | ~$0.03 (6 min) | ~$1.50/mo |
| **Amazon Inspector v2 (ECR `SCAN_ON_PUSH`)** | **$0.00** | ~$0.09/image scan | ~$1.80/mo |
| **Amazon S3 + ECR + CloudWatch + Lambda + SNS** | < $0.05/mo | < $0.05/mo | ~$1.50/mo |
| **Total Estimated Cost** | **~$0.05/day (~$1.45/mo)** | **~$0.15 for demo** | **~$25.20/mo** |

### 11.7 Failure Simulation, Recovery & Cleanup Checklist
- **Failure Simulation & Recovery:** Observed in real pipeline runs—e.g., Gitleaks blocked `application/tests/app.test.js` (`exit status 1`), Trivy blocked unpatched Alpine/npm CVEs, and Inspector2 blocked `node:22-alpine3.23` (`13 HIGH` CVEs); after fixing and pushing `ba1128d`, pipeline execution `03711a97-eb92-467e-9d96-bc820a975843` recovered and **Succeeded** end-to-end. You can also demo any of `scenarios/scenario-1..3` live.
- **Git Branching Strategy:** Feature/documentation changes are developed on dedicated branches (e.g., `feat/rubric-completeness`) and merged into `main` via `--no-ff` merge commits.
- **Post-Demo Cleanup:**
  ```bash
  cd terraform && terraform destroy
  ```

