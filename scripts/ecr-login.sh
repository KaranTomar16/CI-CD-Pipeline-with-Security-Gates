#!/bin/bash
# ============================================================
# scripts/ecr-login.sh — Authenticate Docker with ECR
# Usage: bash scripts/ecr-login.sh [REGION] [PROFILE]
# ============================================================

set -euo pipefail

AWS_REGION="${1:-${AWS_DEFAULT_REGION:-us-east-1}}"
AWS_PROFILE="${2:-default}"

echo "Authenticating Docker with ECR..."
echo "  Region  : ${AWS_REGION}"
echo "  Profile : ${AWS_PROFILE}"

ACCOUNT_ID=$(aws sts get-caller-identity \
               --query Account \
               --output text \
               --profile "${AWS_PROFILE}" 2>/dev/null)

ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

aws ecr get-login-password \
    --region  "${AWS_REGION}" \
    --profile "${AWS_PROFILE}" | \
  docker login \
    --username AWS \
    --password-stdin \
    "${ECR_REGISTRY}"

echo "✅ Logged in to ECR: ${ECR_REGISTRY}"
echo "   Export: export ECR_REGISTRY=${ECR_REGISTRY}"
