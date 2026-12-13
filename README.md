# UC08 – DevSecOps Pipeline with Security Scanning & Secret Management (Unit 5, CO5)

An end-to-end, low-cost, production-style AWS DevSecOps CI/CD pipeline built with **Terraform**, **GitHub**, **AWS CodePipeline**, **AWS CodeBuild**, **Amazon ECR**, **Amazon Inspector v2**, **AWS Secrets Manager**, **AWS KMS**, **IAM**, **Amazon S3**, **CloudWatch**, and **Amazon ECS Fargate**.

> **Interactive Visual Dashboard:** Open [`visual/index.html`](visual/index.html) directly in any web browser to explore the pipeline architecture, simulate all 4 viva scenarios, and inspect the stage-by-stage IAM least-privilege matrix.

---

## 1. Architecture Overview

```mermaid
flowchart LR
    GH["GitHub Repository\n(App + Dockerfile + Terraform)"] -->|"CodeConnections Webhook"| CP["AWS CodePipeline"]

    subgraph Stage2["Stage 2: Security_Scan (CodeBuild)"]
        GL["Gitleaks\n(Secrets)"]
        BD["Bandit\n(Python SAST)"]
        NPM["npm audit\n(Node SCA)"]
        GATE1["evaluate_security_gate.py"]
        GL --> GATE1
        BD --> GATE1
        NPM --> GATE1
    end

    subgraph Stage3["Stage 3: Build_And_Container_Scan"]
        DK["Docker Build\n(node:22-alpine)"]
        TV["Trivy Scan\n(HIGH/CRITICAL Gate)"]
        DK --> TV
    end

    subgraph Stage4["Stage 4: Inspector_Security_Gate"]
        ECR["Amazon ECR\n(KMS Encrypted)"]
        INSP["Amazon Inspector v2\n(Synchronous Gate)"]
        ECR --> INSP
    end

    subgraph Stage5["Stage 5: Deploy"]
        ECS["Amazon ECS Fargate\n(Non-root App)"]
        SM["AWS Secrets Manager\n(30-Day Rotation)"]
        SM -->|"Runtime Injection"| ECS
    end

    CP --> Stage2 --> Stage3 --> Stage4 --> Stage5

    KMS["AWS KMS CMK\n(Annual Rotation)"] -.->|"Encrypts"| ECR
    KMS -.->|"Encrypts"| SM
    KMS -.->|"Encrypts"| S3["S3 Artifacts & Reports"]
    KMS -.->|"Encrypts"| CW["CloudWatch Logs & SNS Alerts"]
    Stage2 -.->|"Reports"| S3
    Stage3 -.->|"Reports"| S3
    Stage4 -.->|"Reports & Alarms"| CW
```

### Architecture & Security Diagrams

> See [`docs/system-architecture-and-viva-guide.md`](docs/system-architecture-and-viva-guide.md) for the complete AWS service breakdown, Well-Architected mapping, cost estimate, rollback guide, and viva Q&As.

#### End-to-End AWS DevSecOps CI/CD Architecture
![End-to-End AWS DevSecOps Architecture](docs/architecture-diagram.png)

#### Security Gates & Policy Enforcement Flow
![Security Gates & Policy Enforcement Flow](docs/security-gates-diagram.png)

#### Multi-Stage Docker Hardening & Runtime Secrets Injection
![Container Hardening & Runtime Secrets Injection](docs/container-secrets-diagram.png)

#### Multi-AZ Network Topology, Environment Parity & Cost Optimization
![Multi-AZ Network Topology & Cost Optimization](docs/network-cost-diagram.png)

---

## 2. Repository Structure

```text
.
├── application/
│   ├── src/
│   │   ├── config/secrets.js        # Secrets Manager + ECS env-var loader (no hardcoded secrets)
│   │   ├── db/mysql.js              # MySQL pool & healthcheck
│   │   ├── python/audit_helper.py   # Python telemetry/policy helper scanned by Bandit
│   │   ├── app.js                   # Express API (/health, /, /api/status)
│   │   └── server.js                # Graceful SIGTERM server entrypoint
│   ├── tests/app.test.js            # Node.js built-in test runner unit tests
│   ├── package.json
│   ├── requirements.txt
│   └── Dockerfile                   # Multi-stage, non-root node:22-alpine container
├── security/
│   ├── bandit.yaml                  # Bandit SAST configuration
│   ├── trivy.yaml                   # Trivy HIGH/CRITICAL fail policy
│   ├── .gitleaks.toml               # Gitleaks default + custom MySQL/password rules
│   └── gate-policy.json             # Unified thresholds across all 4 scanners + Inspector
├── buildspec/
│   ├── security-scan.yml            # Stage 2: Gitleaks + Bandit + npm audit + S3 report upload
│   ├── build.yml                    # Stage 3: Docker build + Trivy gate + ECR push
│   ├── inspector-gate.yml           # Stage 4: Synchronous Amazon Inspector v2 gate
│   └── deploy.yml                   # Stage 5: Verified ECS Fargate deployment
├── scripts/
│   ├── evaluate_security_gate.py    # Parses scanner JSONs and enforces gate-policy.json
│   ├── inspector_gate.py            # Polls Inspector2 coverage & findings synchronously
│   └── local_gate_check.sh          # Local pre-push check runner
├── terraform/
│   ├── modules/
│   │   ├── kms/                     # Customer-managed KMS key with rotation & service policies
│   │   ├── s3/                      # KMS-encrypted pipeline artifacts & security reports buckets
│   │   ├── ecr/                     # KMS-encrypted ECR repo + lifecycle + Inspector2 enabler
│   │   ├── secrets-manager/         # MySQL secret + KMS encryption + 30-day Lambda rotation
│   │   ├── iam/                     # 7 least-privilege IAM roles isolated per pipeline stage
│   │   ├── ecs/                     # Low-cost ECS Fargate cluster, task definition & service
│   │   └── codepipeline/            # CodeBuild projects, CodePipeline, CloudWatch alarms & dashboard
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── providers.tf
│   ├── versions.tf
│   └── terraform.tfvars.example
├── scenarios/
│   ├── scenario-1-hardcoded-secret/
│   ├── scenario-2-vulnerable-dependency/
│   ├── scenario-3-vulnerable-docker-image/
│   └── scenario-4-secure-deployment/
├── docs/
│   └── before-after-comparison.md
├── reports/                         # Generated scan reports during CI / local checks
└── visual/
    └── index.html                   # Interactive visual architecture & viva scenario simulator
```

---

## 3. Security Scanners & Policy Gates

| Tool | Scope | Policy (`security/gate-policy.json`) | Pipeline Stage |
|---|---|---|---|
| **Gitleaks** | Hardcoded secrets, AWS keys, MySQL URIs | `maxSecretsAllowed: 0` | `Security_Scan` |
| **Bandit** | Python SAST (`application/src/python`) | `maxHighAllowed: 0`, `maxMediumAllowed: 5` | `Security_Scan` |
| **npm audit** | Node.js dependency CVEs (`application/`) | `maxCriticalAllowed: 0`, `maxHighAllowed: 0` | `Security_Scan` |
| **Trivy** | Built Docker image OS & library CVEs | `maxCriticalAllowed: 0`, `maxHighAllowed: 0` | `Build_And_Container_Scan` |
| **Amazon Inspector v2** | Synchronous ECR digest assessment | `maxCriticalAllowed: 0`, `maxHighAllowed: 0` | `Inspector_Security_Gate` |

---

## 4. Step-by-Step Setup & Execution Guide

### Prerequisites
- An AWS account with permissions to create IAM, KMS, S3, ECR, Inspector2, Secrets Manager, Lambda, CodeBuild, CodePipeline, ECS, and CloudWatch resources.
- [Terraform >= 1.6](https://developer.hashicorp.com/terraform/downloads), [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html), [Git](https://git-scm.com/), and a **GitHub** account.
- Configured AWS CLI credentials (`aws configure`).

### Step 1: Push This Repository to GitHub
```bash
git init
git add .
git commit -m "feat: initialize UC08 DevSecOps pipeline"
git branch -M main
git remote add origin https://github.com/<YOUR_GITHUB_USERNAME>/<YOUR_REPO>.git
git push -u origin main
```

### Step 2: Generate `package-lock.json` for `npm audit`
CodeBuild's `npm ci` and `npm audit` work best with a committed lockfile:
```bash
cd application
npm install
cd ..
git add application/package-lock.json
git commit -m "chore: add package-lock.json for npm audit"
git push origin main
```

### Step 3: Provision AWS Infrastructure with Terraform
```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```
Edit `terraform/terraform.tfvars` and set `github_repo = "<YOUR_GITHUB_USERNAME>/<YOUR_REPO>"` (and optionally `alert_email` for SNS alerts). Then run:
```bash
terraform init
terraform plan
terraform apply
```

### Step 4: Authorize the GitHub CodeConnections Link (One-Time Manual Step)
1. Open the **AWS Console** -> **Developer Tools** -> **Settings** -> **Connections**.
2. Select `uc08-devsecops-github` (status: **Pending**).
3. Click **Update pending connection** -> **Install a new app** -> authorize your GitHub repository.
4. Once status becomes **Available**, release a pipeline run:
   ```bash
   aws codepipeline start-pipeline-execution --name uc08-devsecops-pipeline
   ```

### Step 5: Run the 4 Viva Demonstration Scenarios
Follow the exact instructions inside each scenario folder:
1. [`scenarios/scenario-1-hardcoded-secret/README.md`](scenarios/scenario-1-hardcoded-secret/README.md) — **BLOCKED** by Gitleaks & Bandit
2. [`scenarios/scenario-2-vulnerable-dependency/README.md`](scenarios/scenario-2-vulnerable-dependency/README.md) — **BLOCKED** by `npm audit`
3. [`scenarios/scenario-3-vulnerable-docker-image/README.md`](scenarios/scenario-3-vulnerable-docker-image/README.md) — **BLOCKED** by Trivy & Amazon Inspector Gate
4. [`scenarios/scenario-4-secure-deployment/README.md`](scenarios/scenario-4-secure-deployment/README.md) — **PASSED** end-to-end deployment

To see the live running ECS Fargate container during Scenario 4, set `ecs_desired_count = 1` in `terraform/terraform.tfvars` and run `terraform apply` after the first ECR image push succeeds.

### Step 6: Inspect Evidence for Submission
- **Pipeline Executions:** AWS Console -> **CodePipeline** -> `uc08-devsecops-pipeline`
- **Scan Reports (Encrypted in S3):** `aws s3 ls s3://<reports_bucket>/executions/ --recursive`
- **CloudWatch Dashboard & Alarm:** AWS Console -> **CloudWatch** -> **Dashboards** -> `uc08-devsecops-security-dashboard`
- **Secrets Manager & Rotation:** AWS Console -> **Secrets Manager** -> `uc08-devsecops/mysql/credentials`
- **Before/After Analysis:** [`docs/before-after-comparison.md`](docs/before-after-comparison.md)

---

## 5. Low-Cost Design & Cleanup (`terraform destroy`)

This architecture minimizes AWS spend during evaluation:
- **No NAT Gateway** (~$32/mo saved): ECS Fargate uses default VPC public subnets when `ecs_desired_count = 1`.
- **No idle RDS instance** (~$15–30/mo saved): Secrets Manager stores MySQL credentials and rotates them via a serverless Lambda; the app supports runtime MySQL connectivity or stateless demo mode.
- **`ecs_desired_count = 0` by default**: Prevents Fargate charges until you set it to `1` for your live demo.
- **KMS CMK + Secrets Manager + Inspector** cost only a few cents per day while provisioned.

**When finished with your viva/evaluation, destroy all resources immediately:**
```bash
cd terraform
terraform destroy
```
