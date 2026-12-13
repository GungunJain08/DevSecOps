# Scenario 3: Vulnerable Docker Image (BLOCKED)

## Objective
Demonstrate container image vulnerability blocking at **two layers**:
1. **Shift-left pre-push scan** via **Trivy** in `buildspec/build.yml` (prevents vulnerable images from entering ECR).
2. **Post-push registry assessment** via **Amazon Inspector v2** in `buildspec/inspector-gate.yml` (synchronous gate blocking ECS deployment even if an image enters ECR).

## How to Run in Your Live Pipeline
1. Temporarily swap `application/Dockerfile` with `scenarios/scenario-3-vulnerable-docker-image/Dockerfile.vulnerable`:
   ```bash
   cp scenarios/scenario-3-vulnerable-docker-image/Dockerfile.vulnerable application/Dockerfile
   git add application/Dockerfile
   git commit -m "test: simulate vulnerable outdated base image"
   git push origin main
   ```

## Expected Pipeline Behavior
- **Security_Scan**: Passes (source code & npm dependencies are clean).
- **Build_And_Container_Scan**:
  - Docker builds the image based on `node:14-buster`.
  - **Trivy** (`security/trivy.yaml`) detects dozens of **HIGH** and **CRITICAL** OS/OpenSSL CVEs and exits with code `1`.
  - `evaluate_security_gate.py` prints `[BLOCKED] trivy` and aborts before `docker push`!
- **Optional Inspector Gate Test**: To demonstrate the **Amazon Inspector Gate** specifically in your viva, temporarily push an unpatched image tag to ECR and trigger `inspector-gate`; `scripts/inspector_gate.py` polls `inspector2 list-findings` and exits `1` when `CRITICAL > 0` or `HIGH > 0`.

## Cleanup After Demo
```bash
git checkout HEAD~1 -- application/Dockerfile
git commit -m "fix: restore hardened node:22-alpine multi-stage Dockerfile"
git push origin main
```
