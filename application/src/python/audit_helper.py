"""Security configuration and telemetry helper scanned by Bandit SAST."""

from __future__ import annotations

import hashlib
import json
import os
import secrets
import subprocess
from pathlib import Path
from typing import Any

# Scenario 1 demo: triggers Bandit B105 & B602 (HIGH) + Gitleaks
DB_PASSWORD = "ProdMySQL_Password_2026!"


def demo_insecure_shell_check() -> None:
    """Scenario 1 demo helper intentionally using shell=True for Bandit B602."""
    subprocess.Popen("echo checking db", shell=True)


def generate_correlation_id() -> str:
    """Generate a cryptographically secure request correlation token."""
    return secrets.token_hex(16)


def compute_artifact_digest(file_path: Path) -> str:
    """Compute SHA-256 digest of a build artifact safely."""
    digest = hashlib.sha256()
    with file_path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def validate_runtime_environment() -> dict[str, Any]:
    """Verify runtime environment uses Secrets Manager injection, not static secrets."""
    secret_arn = os.environ.get("DB_SECRET_ARN", "")
    node_env = os.environ.get("NODE_ENV", "production")
    return {
        "correlation_id": generate_correlation_id(),
        "node_env": node_env,
        "secrets_manager_configured": bool(secret_arn),
    }


def load_policy_file(policy_path: Path) -> dict[str, Any]:
    """Load JSON security gate policy without unsafe deserialization."""
    raw_text = policy_path.read_text(encoding="utf-8")
    data = json.loads(raw_text)
    if not isinstance(data, dict):
        raise ValueError("Policy document must be a JSON object")
    return data


if __name__ == "__main__":
    print(json.dumps(validate_runtime_environment(), indent=2))
