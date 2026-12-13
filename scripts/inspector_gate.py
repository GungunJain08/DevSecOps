#!/usr/bin/env python3
"""Synchronous Amazon Inspector v2 deployment gate for ECR container images.

Amazon Inspector scans ECR images asynchronously after push. This gate polls
Inspector2 coverage and findings for the exact image digest and blocks the
CodePipeline deployment stage if HIGH or CRITICAL thresholds are violated.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
from pathlib import Path
from typing import Any


def run_aws_json(args: list[str]) -> dict[str, Any]:
    """Execute an AWS CLI command and parse JSON output."""
    proc = subprocess.run(
        ["aws", *args, "--output", "json"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"AWS CLI failed ({' '.join(args)}): {proc.stderr.strip()}")
    return json.loads(proc.stdout or "{}")


def wait_for_inspector_scan(repo_name: str, image_digest: str, timeout_s: int, interval_s: int) -> str:
    """Wait until Amazon Inspector2 reports active coverage for the ECR image."""
    deadline = time.monotonic() + timeout_s
    filter_criteria = json.dumps(
        {
            "ecrRepositoryName": [{"comparison": "EQUALS", "value": repo_name}],
            "resourceType": [{"comparison": "EQUALS", "value": "AWS_ECR_CONTAINER_IMAGE"}],
        }
    )

    while time.monotonic() < deadline:
        try:
            cov = run_aws_json(["inspector2", "list-coverage", "--filter-criteria", filter_criteria])
            for item in cov.get("coveredResources", []):
                resource_id = item.get("resourceId", "")
                meta = item.get("resourceMetadata", {}).get("ecrImage", {})
                if meta.get("imageHash") == image_digest or resource_id.endswith(f"/{image_digest}"):
                    scan_status = item.get("scanStatus", {})
                    status_code = scan_status.get("statusCode", "UNKNOWN")
                    reason = scan_status.get("reason", "")
                    print(f"Inspector coverage for {image_digest}: status={status_code} ({reason})")
                    if status_code == "ACTIVE":
                        return "ACTIVE"
                    if status_code == "INACTIVE" and reason == "SCAN_FREQUENCY_SCAN_ON_PUSH" and item.get("lastScannedAt"):
                        return "ACTIVE"
                    if status_code == "INACTIVE" and reason in ("UNSUPPORTED_OS", "UNSUPPORTED_IMAGE"):
                        return f"INACTIVE:{reason}"
        except RuntimeError as exc:
            print(f"Waiting for Inspector coverage ({exc})...")

        time.sleep(interval_s)

    return "TIMEOUT"


def fetch_inspector_findings(repo_name: str, image_digest: str) -> list[dict[str, Any]]:
    """Fetch active Inspector2 findings for the target ECR image digest."""
    filter_criteria = json.dumps(
        {
            "ecrImageRepositoryName": [{"comparison": "EQUALS", "value": repo_name}],
            "ecrImageHash": [{"comparison": "EQUALS", "value": image_digest}],
            "findingStatus": [{"comparison": "EQUALS", "value": "ACTIVE"}],
        }
    )
    findings: list[dict[str, Any]] = []
    next_token: str | None = None

    while True:
        cmd = ["inspector2", "list-findings", "--filter-criteria", filter_criteria, "--max-results", "100"]
        if next_token:
            cmd.extend(["--next-token", next_token])
        resp = run_aws_json(cmd)
        findings.extend(resp.get("findings", []))
        next_token = resp.get("nextToken")
        if not next_token:
            break

    return findings


def main() -> int:
    parser = argparse.ArgumentParser(description="Enforce Amazon Inspector v2 deployment gate.")
    parser.add_argument("--metadata", default="image-metadata.json")
    parser.add_argument("--policy", default="security/gate-policy.json")
    parser.add_argument("--output", default="reports/inspector-report.json")
    args = parser.parse_args()

    metadata = json.loads(Path(args.metadata).read_text(encoding="utf-8"))
    policy = json.loads(Path(args.policy).read_text(encoding="utf-8"))
    inspector_policy = policy.get("gates", {}).get("amazonInspector", {})

    repo_name = metadata["repositoryName"]
    image_digest = metadata["imageDigest"]
    timeout_s = int(inspector_policy.get("pollTimeoutSeconds", 300))
    interval_s = int(inspector_policy.get("pollIntervalSeconds", 15))
    max_critical = int(inspector_policy.get("maxCriticalAllowed", 0))
    max_high = int(inspector_policy.get("maxHighAllowed", 0))

    coverage_status = wait_for_inspector_scan(repo_name, image_digest, timeout_s, interval_s)
    findings = fetch_inspector_findings(repo_name, image_digest)

    counts = {"CRITICAL": 0, "HIGH": 0, "MEDIUM": 0, "LOW": 0, "INFORMATIONAL": 0}
    summarized = []
    for f in findings:
        sev = str(f.get("severity", "INFORMATIONAL")).upper()
        counts[sev] = counts.get(sev, 0) + 1
        if sev in ("CRITICAL", "HIGH"):
            summarized.append(
                {
                    "findingArn": f.get("findingArn"),
                    "title": f.get("title"),
                    "severity": sev,
                    "type": f.get("type"),
                    "inspectorScore": f.get("inspectorScore"),
                }
            )

    passed = (
        coverage_status == "ACTIVE"
        and counts.get("CRITICAL", 0) <= max_critical
        and counts.get("HIGH", 0) <= max_high
    )

    report = {
        "repositoryName": repo_name,
        "imageDigest": image_digest,
        "coverageStatus": coverage_status,
        "counts": counts,
        "thresholds": {"maxCriticalAllowed": max_critical, "maxHighAllowed": max_high},
        "passed": passed,
        "blockingFindings": summarized[:25],
    }

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(report, indent=2), encoding="utf-8")

    print("\n=== AMAZON INSPECTOR DEPLOYMENT GATE ===")
    print(f"Image: {repo_name}@{image_digest}")
    print(f"Coverage Status: {coverage_status}")
    print(f"Findings: CRITICAL={counts['CRITICAL']}, HIGH={counts['HIGH']}, MEDIUM={counts['MEDIUM']}, LOW={counts['LOW']}")
    print(f"Result: {'PASSED' if passed else 'BLOCKED'}\n")

    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
