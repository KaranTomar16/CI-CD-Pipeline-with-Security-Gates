#!/bin/bash
# ============================================================
# EC2 User Data — Bootstrap Script
# Runs once on first instance launch. Installs Docker,
# authenticates with ECR, and starts the application.
# Environment variables are injected by Terraform.
# ============================================================

set -euo pipefail
exec > >(tee /var/log/userdata.log | logger -t userdata -s 2>/dev/console) 2>&1

echo "=== [$(date)] Starting EC2 bootstrap ==="

# ── System update ────────────────────────────────────────────
apt-get update -y
apt-get upgrade -y
apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    unzip \
    jq \
    awscli

# ── Install Docker ───────────────────────────────────────────
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
    gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
  tee /etc/apt/sources.list.d/docker.list > /dev/null

apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

systemctl enable docker
systemctl start docker

# Add ubuntu user to docker group
usermod -aG docker ubuntu

echo "=== [$(date)] Docker installed successfully ==="

# ── ECR Login & Pull ─────────────────────────────────────────
AWS_REGION=$(curl -s http://169.254.169.254/latest/meta-data/placement/region)
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
ECR_REPO="cicd-security-pipeline"
IMAGE_TAG="latest"

echo "=== [$(date)] Logging into ECR: ${ECR_REGISTRY} ==="
aws ecr get-login-password --region "${AWS_REGION}" | \
    docker login --username AWS --password-stdin "${ECR_REGISTRY}"

echo "=== [$(date)] Pulling image: ${ECR_REGISTRY}/${ECR_REPO}:${IMAGE_TAG} ==="
docker pull "${ECR_REGISTRY}/${ECR_REPO}:${IMAGE_TAG}"

# ── Start Application ─────────────────────────────────────────
echo "=== [$(date)] Starting application container ==="
docker stop cicd-app 2>/dev/null || true
docker rm   cicd-app 2>/dev/null || true

docker run -d \
    --name cicd-app \
    --restart unless-stopped \
    -p 5000:5000 \
    -e APP_ENV=production \
    -e AWS_DEFAULT_REGION="${AWS_REGION}" \
    "${ECR_REGISTRY}/${ECR_REPO}:${IMAGE_TAG}"

echo "=== [$(date)] Application started. Verifying health... ==="
sleep 10
curl -fsS "http://localhost:5000/health" | jq . || echo "Health check failed — check logs"

echo "=== [$(date)] Bootstrap complete ==="
