"""AWS Secrets Manager 4-step rotation Lambda for UC08 DevSecOps MySQL secret."""

from __future__ import annotations

import json
import os
import boto3


def lambda_handler(event: dict, _context: object) -> None:
    arn = event["SecretId"]
    token = event["ClientRequestToken"]
    step = event["Step"]

    client = boto3.client("secretsmanager")
    metadata = client.describe_secret(SecretId=arn)
    if not metadata.get("RotationEnabled"):
        raise ValueError(f"Secret {arn} is not enabled for rotation")

    versions = metadata.get("VersionIdsToStages", {})
    if token not in versions:
        raise ValueError(f"Secret version {token} has no stage for rotation")
    if "AWSCURRENT" in versions[token]:
        return
    if "AWSPENDING" not in versions[token]:
        raise ValueError(f"Secret version {token} not set as AWSPENDING")

    if step == "createSecret":
        _create_secret(client, arn, token)
    elif step == "setSecret":
        _set_secret(client, arn, token)
    elif step == "testSecret":
        _test_secret(client, arn, token)
    elif step == "finishSecret":
        _finish_secret(client, arn, token, versions)
    else:
        raise ValueError(f"Invalid rotation step: {step}")


def _create_secret(client: object, arn: str, token: str) -> None:
    try:
        client.get_secret_value(SecretId=arn, VersionId=token, VersionStage="AWSPENDING")
        return
    except client.exceptions.ResourceNotFoundException:
        pass

    current = client.get_secret_value(SecretId=arn, VersionStage="AWSCURRENT")
    secret_dict = json.loads(current["SecretString"])
    pw_resp = client.get_random_password(
        PasswordLength=24,
        ExcludeCharacters='/@"\\\'',
    )
    secret_dict["password"] = pw_resp["RandomPassword"]

    client.put_secret_value(
        SecretId=arn,
        ClientRequestToken=token,
        SecretString=json.dumps(secret_dict),
        VersionStages=["AWSPENDING"],
    )


def _set_secret(client: object, arn: str, token: str) -> None:
    # In environments with an active RDS instance, update the DB user password here.
    # For the standalone low-cost demo (without RDS), validate the pending payload exists.
    pending = client.get_secret_value(SecretId=arn, VersionId=token, VersionStage="AWSPENDING")
    payload = json.loads(pending["SecretString"])
    if not payload.get("password") or not payload.get("username"):
        raise ValueError("Pending secret missing required credential fields")


def _test_secret(client: object, arn: str, token: str) -> None:
    pending = client.get_secret_value(SecretId=arn, VersionId=token, VersionStage="AWSPENDING")
    payload = json.loads(pending["SecretString"])
    if len(payload.get("password", "")) < 16:
        raise ValueError("Pending password does not meet complexity policy")


def _finish_secret(client: object, arn: str, token: str, versions: dict) -> None:
    current_version = None
    for version_id, stages in versions.items():
        if "AWSCURRENT" in stages:
            if version_id == token:
                return
            current_version = version_id
            break

    client.update_secret_version_stage(
        SecretId=arn,
        VersionStage="AWSCURRENT",
        MoveToVersionId=token,
        RemoveFromVersionId=current_version,
    )
