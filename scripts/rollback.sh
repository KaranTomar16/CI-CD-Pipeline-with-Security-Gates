#!/bin/bash
# ============================================================
# scripts/rollback.sh — Roll back EC2 to a previous image tag
# Usage: bash scripts/rollback.sh <IMAGE_TAG> [REASON]
# ============================================================

set -euo pipefail

if [ -f ".env" ]; then
  # shellcheck disable=SC1091
  source .env
fi

IMAGE_TAG="${1:?Usage: rollback.sh <image_tag> [reason]}"
REASON="${2:-Manual rollback}"
EC2_HOST="${EC2_HOST:?EC2_HOST env var required}"
EC2_USER="${EC2_USER:-ubuntu}"
EC2_SSH_KEY_PATH="${EC2_SSH_KEY_PATH:-~/.ssh/cicd-deploy-key.pem}"
ECR_REGISTRY="${ECR_REGISTRY:?ECR_REGISTRY env var required}"
ECR_REPOSITORY="${ECR_REPOSITORY:-cicd-security-pipeline}"
AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"

IMAGE="${ECR_REGISTRY}/${ECR_REPOSITORY}:${IMAGE_TAG}"

echo "=============================================="
echo "  ⚠️  ROLLBACK INITIATED"
echo "  Image  : ${IMAGE}"
echo "  Reason : ${REASON}"
echo "  Time   : $(date -u)"
echo "=============================================="

# ── Verify image exists in ECR ───────────────────────────────
echo "[1/4] Verifying rollback image in ECR..."
aws ecr describe-images \
  --repository-name "${ECR_REPOSITORY}" \
  --image-ids imageTag="${IMAGE_TAG}" \
  --region "${AWS_DEFAULT_REGION}" > /dev/null || {
    echo "❌ Image tag '${IMAGE_TAG}' not found in ECR!"
    exit 1
}
echo "✅ Image confirmed in ECR"

# ── ECR Login ────────────────────────────────────────────────
echo "[2/4] Authenticating with ECR..."
aws ecr get-login-password --region "${AWS_DEFAULT_REGION}" | \
  docker login --username AWS --password-stdin "${ECR_REGISTRY}"

# ── Execute rollback on EC2 ──────────────────────────────────
echo "[3/4] Executing rollback on EC2..."
ssh -i "${EC2_SSH_KEY_PATH}" \
    -o StrictHostKeyChecking=no \
    -o ConnectTimeout=30 \
    "${EC2_USER}@${EC2_HOST}" \
    "bash -s" << REMOTE
  set -euo pipefail
  echo "Rolling back to: ${IMAGE}"

  aws ecr get-login-password --region "${AWS_DEFAULT_REGION}" | \
    docker login --username AWS --password-stdin "${ECR_REGISTRY}"

  docker pull "${IMAGE}"

  PREV=\$(docker inspect cicd-app --format='{{.Config.Image}}' 2>/dev/null || echo "none")
  echo "Previous image: \${PREV}"

  docker stop cicd-app 2>/dev/null || true
  docker rm   cicd-app 2>/dev/null || true

  docker run -d \
    --name cicd-app \
    --restart unless-stopped \
    -p 5000:5000 \
    -e APP_ENV=production \
    -e AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION}" \
    "${IMAGE}"

  sleep 8
  curl -fsS http://localhost:5000/health || { echo "❌ Rollback health check failed!"; exit 1; }
  echo "✅ Rollback container healthy"
REMOTE

# ── Verify from runner ───────────────────────────────────────
echo "[4/4] Post-rollback health verification..."
bash "$(dirname "$0")/health-check.sh" "http://${EC2_HOST}:5000/health" 10 5

echo ""
echo "✅ Rollback complete!"
echo "   Running: ${IMAGE}"
echo "   URL    : http://${EC2_HOST}:5000"
