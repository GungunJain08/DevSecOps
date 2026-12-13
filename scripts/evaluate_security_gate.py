#!/usr/bin/env python3
"""Unified security gate evaluator for Gitleaks, Bandit, npm audit, and Trivy."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any


def load_json(path: Path, default: Any) -> Any:
    if not path.exists():
        return default
    text = path.read_text(encoding="utf-8").strip()
    if not text:
        return default
    return json.loads(text)


def evaluate_gitleaks(report_path: Path, policy: dict[str, Any]) -> dict[str, Any]:
    findings = load_json(report_path, [])
    if not isinstance(findings, list):
        findings = findings.get("findings", []) if isinstance(findings, dict) else []
    count = len(findings)
    max_allowed = int(policy.get("maxSecretsAllowed", 0))
    passed = count <= max_allowed
    return {
        "tool": "gitleaks",
        "findings_count": count,
        "threshold": f"<= {max_allowed}",
        "passed": passed,
        "details": [
            {
                "rule": f.get("RuleID", "unknown"),
                "file": f.get("File", "unknown"),
                "line": f.get("StartLine", 0),
            }
            for f in findings[:10]
        ],
    }


def evaluate_bandit(report_path: Path, policy: dict[str, Any]) -> dict[str, Any]:
    data = load_json(report_path, {"results": []})
    results = data.get("results", [])
    counts = {"HIGH": 0, "MEDIUM": 0, "LOW": 0}
    for item in results:
        sev = str(item.get("issue_severity", "")).upper()
        if sev in counts:
            counts[sev] += 1

    max_high = int(policy.get("maxHighAllowed", 0))
    max_medium = int(policy.get("maxMediumAllowed", 5))
    passed = counts["HIGH"] <= max_high and counts["MEDIUM"] <= max_medium
    return {
        "tool": "bandit",
        "counts": counts,
        "threshold": f"HIGH <= {max_high}, MEDIUM <= {max_medium}",
        "passed": passed,
        "details": [
            {
                "test_id": r.get("test_id"),
                "severity": r.get("issue_severity"),
                "file": r.get("filename"),
                "line": r.get("line_number"),
                "text": r.get("issue_text"),
            }
            for r in results[:10]
        ],
    }


def evaluate_npm_audit(report_path: Path, policy: dict[str, Any]) -> dict[str, Any]:
    data = load_json(report_path, {})
    vulns = data.get("metadata", {}).get("vulnerabilities", {})
    critical = int(vulns.get("critical", 0))
    high = int(vulns.get("high", 0))
    moderate = int(vulns.get("moderate", 0))
    low = int(vulns.get("low", 0))

    max_critical = int(policy.get("maxCriticalAllowed", 0))
    max_high = int(policy.get("maxHighAllowed", 0))
    passed = critical <= max_critical and high <= max_high

    advisories = []
    for pkg_name, info in (data.get("vulnerabilities") or {}).items():
        if str(info.get("severity", "")).lower() in ("high", "critical"):
            advisories.append({"package": pkg_name, "severity": info.get("severity")})

    return {
        "tool": "npm_audit",
        "counts": {
            "critical": critical,
            "high": high,
            "moderate": moderate,
            "low": low,
        },
        "threshold": f"CRITICAL <= {max_critical}, HIGH <= {max_high}",
        "passed": passed,
        "details": advisories[:10],
    }


def evaluate_trivy(report_path: Path, policy: dict[str, Any]) -> dict[str, Any]:
    data = load_json(report_path, {"Results": []})
    counts = {"CRITICAL": 0, "HIGH": 0, "MEDIUM": 0, "LOW": 0}
    sample = []
    for result in data.get("Results", []) or []:
        for vuln in result.get("Vulnerabilities", []) or []:
            sev = str(vuln.get("Severity", "")).upper()
            if sev in counts:
                counts[sev] += 1
            if sev in ("CRITICAL", "HIGH") and len(sample) < 10:
                sample.append(
                    {
                        "id": vuln.get("VulnerabilityID"),
                        "pkg": vuln.get("PkgName"),
                        "installed": vuln.get("InstalledVersion"),
                        "fixed": vuln.get("FixedVersion"),
                        "severity": sev,
                    }
                )

    max_critical = int(policy.get("maxCriticalAllowed", 0))
    max_high = int(policy.get("maxHighAllowed", 0))
    passed = counts["CRITICAL"] <= max_critical and counts["HIGH"] <= max_high
    return {
        "tool": "trivy",
        "counts": counts,
        "threshold": f"CRITICAL <= {max_critical}, HIGH <= {max_high}",
        "passed": passed,
        "details": sample,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Evaluate DevSecOps security gate thresholds.")
    parser.add_argument("--stage", required=True, choices=["security-scan", "container-scan", "all"])
    parser.add_argument("--policy", default="security/gate-policy.json")
    parser.add_argument("--reports-dir", default="reports")
    args = parser.parse_args()

    policy_doc = load_json(Path(args.policy), {})
    gates = policy_doc.get("gates", {})
    reports_dir = Path(args.reports_dir)

    evaluations = []
    if args.stage in ("security-scan", "all"):
        if gates.get("gitleaks", {}).get("enabled", True):
            evaluations.append(evaluate_gitleaks(reports_dir / "gitleaks-report.json", gates.get("gitleaks", {})))
        if gates.get("bandit", {}).get("enabled", True):
            evaluations.append(evaluate_bandit(reports_dir / "bandit-report.json", gates.get("bandit", {})))
        if gates.get("npmAudit", {}).get("enabled", True):
            evaluations.append(evaluate_npm_audit(reports_dir / "npm-audit-report.json", gates.get("npmAudit", {})))

    if args.stage in ("container-scan", "all"):
        if gates.get("trivy", {}).get("enabled", True):
            evaluations.append(evaluate_trivy(reports_dir / "trivy-report.json", gates.get("trivy", {})))

    overall_passed = all(e["passed"] for e in evaluations)
    summary = {
        "stage": args.stage,
        "overall_passed": overall_passed,
        "evaluations": evaluations,
    }

    summary_path = reports_dir / f"gate-summary-{args.stage}.json"
    summary_path.parent.mkdir(parents=True, exist_ok=True)
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print("\n=== SECURITY GATE EVALUATION SUMMARY ===")
    for item in evaluations:
        status = "PASS" if item["passed"] else "BLOCKED"
        print(f"  [{status}] {item['tool']:10s} | threshold: {item['threshold']}")
    print(f"Overall Stage Result ({args.stage}): {'PASSED' if overall_passed else 'BLOCKED'}\n")

    return 0 if overall_passed else 1


if __name__ == "__main__":
    sys.exit(main())
