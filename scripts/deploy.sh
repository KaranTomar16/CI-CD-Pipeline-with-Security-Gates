#!/bin/bash
# ============================================================
# scripts/deploy.sh — Deploy latest image to EC2
# Usage: bash scripts/deploy.sh [IMAGE_TAG]
# Requires: .env or exported env vars
# ============================================================

set -euo pipefail

# ── Load .env if present ─────────────────────────────────────
if [ -f ".env" ]; then
  # shellcheck disable=SC1091
  source .env
fi

IMAGE_TAG="${1:-latest}"
EC2_HOST="${EC2_HOST:?EC2_HOST env var required}"
EC2_USER="${EC2_USER:-ubuntu}"
EC2_SSH_KEY_PATH="${EC2_SSH_KEY_PATH:-~/.ssh/cicd-deploy-key.pem}"
ECR_REGISTRY="${ECR_REGISTRY:?ECR_REGISTRY env var required}"
ECR_REPOSITORY="${ECR_REPOSITORY:-cicd-security-pipeline}"
AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"

IMAGE="${ECR_REGISTRY}/${ECR_REPOSITORY}:${IMAGE_TAG}"

echo "=============================================="
echo "  CI/CD Security Pipeline — Deploy Script"
echo "  Image  : ${IMAGE}"
echo "  Host   : ${EC2_USER}@${EC2_HOST}"
echo "  Time   : $(date -u)"
echo "=============================================="

# ── Authenticate ECR ─────────────────────────────────────────
echo "[1/4] Authenticating with ECR..."
aws ecr get-login-password --region "${AWS_DEFAULT_REGION}" | \
  docker login --username AWS --password-stdin "${ECR_REGISTRY}"

# ── SSH Deploy ───────────────────────────────────────────────
echo "[2/4] Connecting to EC2 and deploying..."
ssh -i "${EC2_SSH_KEY_PATH}" \
    -o StrictHostKeyChecking=no \
    -o ConnectTimeout=30 \
    "${EC2_USER}@${EC2_HOST}" \
    "bash -s" << REMOTE
  set -euo pipefail
  echo "Pulling image: ${IMAGE}"
  aws ecr get-login-password --region "${AWS_DEFAULT_REGION}" | \
    docker login --username AWS --password-stdin "${ECR_REGISTRY}"
  docker pull "${IMAGE}"

  docker stop cicd-app 2>/dev/null || true
  docker rm   cicd-app 2>/dev/null || true

  docker run -d \
    --name cicd-app \
    --restart unless-stopped \
    -p 5000:5000 \
    -e APP_ENV=production \
    -e AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION}" \
    "${IMAGE}"

  sleep 5
  curl -fsS http://localhost:5000/health || { echo "Health check failed!"; exit 1; }
  echo "✅ Container healthy"
REMOTE

# ── Remote health check ───────────────────────────────────────
echo "[3/4] Running post-deploy health check..."
bash "$(dirname "$0")/health-check.sh" "http://${EC2_HOST}:5000/health" 10 5

# ── Done ──────────────────────────────────────────────────────
echo "[4/4] Cleaning dangling images..."
ssh -i "${EC2_SSH_KEY_PATH}" -o StrictHostKeyChecking=no \
    "${EC2_USER}@${EC2_HOST}" \
    "docker image prune -f --filter 'dangling=true'"

echo ""
echo "✅ Deployment complete!"
echo "   URL: http://${EC2_HOST}:5000"
