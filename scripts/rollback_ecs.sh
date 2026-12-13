#!/usr/bin/env bash
set -euo pipefail

# Roll back an ECS Fargate service to the previous (or specified) task definition revision.
# Usage:
#   ./scripts/rollback_ecs.sh [cluster] [service] [target_revision]
# Example:
#   ./scripts/rollback_ecs.sh uc08-devsecops-cluster uc08-devsecops-service

CLUSTER="${1:-uc08-devsecops-cluster}"
SERVICE="${2:-uc08-devsecops-service}"
TARGET_REV="${3:-}"

CURRENT_TD_ARN=$(aws ecs describe-services \
  --cluster "$CLUSTER" \
  --services "$SERVICE" \
  --query 'services[0].taskDefinition' \
  --output text)

FAMILY=$(echo "$CURRENT_TD_ARN" | sed -E 's|.*task-definition/([^:]+):[0-9]+|\1|')
CURRENT_REV=$(echo "$CURRENT_TD_ARN" | sed -E 's|.*:([0-9]+)$|\1|')

if [ -z "$TARGET_REV" ]; then
  if [ "$CURRENT_REV" -le 1 ]; then
    echo "Error: current revision is $CURRENT_REV; no previous revision exists to roll back to." >&2
    exit 1
  fi
  TARGET_REV=$((CURRENT_REV - 1))
fi

TARGET_TD="${FAMILY}:${TARGET_REV}"
echo "Current Task Definition : $CURRENT_TD_ARN"
echo "Rolling back to         : $TARGET_TD"

aws ecs update-service \
  --cluster "$CLUSTER" \
  --service "$SERVICE" \
  --task-definition "$TARGET_TD" \
  --force-new-deployment \
  --query 'service.{serviceName:serviceName,taskDefinition:taskDefinition,desiredCount:desiredCount}' \
  --output table

DESIRED=$(aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" --query 'services[0].desiredCount' --output text)
if [ "$DESIRED" -gt 0 ]; then
  echo "Waiting for ECS service to stabilize on $TARGET_TD..."
  aws ecs wait services-stable --cluster "$CLUSTER" --services "$SERVICE"
  echo "Rollback complete and service is stable."
else
  echo "Rollback task definition updated (desiredCount=0; will use $TARGET_TD when scaled up)."
fi
