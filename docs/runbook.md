# Operational Runbook — CI/CD Security Pipeline

## Quick Reference

| Action | Command |
|--------|---------|
| Trigger deploy | Push to `main` or manual `cd.yml` dispatch |
| Trigger rollback | `make rollback VERSION=<sha>` or manual `rollback.yml` dispatch |
| Health check | `make health` |
| Run security scan | Manual `security-scan.yml` dispatch |
| Rebuild infra | Manual `terraform.yml` dispatch → action: `apply` |

---

## 1. First-Time Setup

### 1.1 AWS Prerequisites

```bash
# 1. Create Terraform state bucket
aws s3api create-bucket \
  --bucket cicd-security-pipeline-tfstate \
  --region us-east-1
aws s3api put-bucket-versioning \
  --bucket cicd-security-pipeline-tfstate \
  --versioning-configuration Status=Enabled

# 2. Create DynamoDB lock table
aws dynamodb create-table \
  --table-name cicd-security-pipeline-tflock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region us-east-1

# 3. Create GitHub OIDC provider (one-time per AWS account)
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1

# 4. Create EC2 SSH key pair
aws ec2 create-key-pair \
  --key-name cicd-deploy-key \
  --query 'KeyMaterial' \
  --output text > ~/.ssh/cicd-deploy-key.pem
chmod 600 ~/.ssh/cicd-deploy-key.pem
```

### 1.2 Terraform Apply

```bash
cd infra/
terraform init
terraform plan -var="environment=production"
terraform apply -var="environment=production"
```

### 1.3 GitHub Repository Secrets & Variables

Navigate to **Settings → Secrets and variables → Actions**:

**Secrets (sensitive):**

| Name | Value |
|------|-------|
| `AWS_OIDC_ROLE_ARN` | ARN from `terraform output iam_github_actions_role_arn` |
| `EC2_HOST` | Public DNS/IP of EC2 from `terraform output ec2_public_dns` |
| `EC2_SSH_KEY` | Contents of `~/.ssh/cicd-deploy-key.pem` |

**Variables (non-sensitive):**

| Name | Value |
|------|-------|
| `AWS_REGION` | `us-east-1` |
| `ECR_REPOSITORY` | `cicd-security-pipeline` |
| `EC2_USER` | `ubuntu` |

---

## 2. Deploying a Release

### Automatic Deploy (recommended)
Push to `main` branch → CI runs → if all gates pass → CD deploys automatically.

### Manual Deploy
1. Go to **Actions → CD — Deploy to AWS EC2**
2. Click **Run workflow**
3. Optionally provide a specific image tag (default: latest SHA)

---

## 3. Rolling Back

### Via GitHub Actions (recommended)
1. Go to **Actions → Rollback — Revert to Previous Version**
2. Click **Run workflow**
3. Enter the `version` (git SHA of the image to roll back to)
4. Enter a `reason` for audit trail

### Via CLI
```bash
# Find available tags in ECR
aws ecr list-images \
  --repository-name cicd-security-pipeline \
  --query 'imageIds[*].imageTag' \
  --output table

# Execute rollback
make rollback VERSION=<git-sha>
# or
bash scripts/rollback.sh <git-sha> "Reason for rollback"
```

---

## 4. Trivy Security Gate

### What it does
- Runs on every `ci.yml` execution after Docker build
- Scans for **HIGH** and **CRITICAL** CVEs in OS packages and libraries
- **Exit code 1** if any found → image is **never pushed to ECR**
- Uploads SARIF report to **GitHub Security tab** always (even on failure)

### If the gate blocks your image

```bash
# Scan locally to see findings
make scan

# Or with JSON output for analysis
make scan-json
cat trivy-results.json | jq '.Results[].Vulnerabilities[] | {id:.VulnerabilityID, severity:.Severity, pkg:.PkgName}'
```

**To add a justified exception** (use sparingly):
```
# .trivyignore
CVE-XXXX-XXXXX  # [EXPIRES: YYYY-MM-DD] Reason: <justification>
```

---

## 5. Secret Rotation

### AWS OIDC (preferred — no rotation needed)
OIDC tokens are ephemeral per-job. No rotation required.

### EC2 SSH Key
```bash
# 1. Generate new key pair
aws ec2 create-key-pair --key-name cicd-deploy-key-v2 ...

# 2. Add new public key to EC2
ssh -i old-key.pem ubuntu@<EC2_HOST> \
  "echo '<new-public-key>' >> ~/.ssh/authorized_keys"

# 3. Update GitHub Secret EC2_SSH_KEY with new private key

# 4. Remove old key from EC2
ssh -i new-key.pem ubuntu@<EC2_HOST> \
  "sed -i '/old-key-fingerprint/d' ~/.ssh/authorized_keys"
```

---

## 6. Troubleshooting

| Symptom | Check |
|---------|-------|
| CI fails at Trivy step | `make scan` locally, check `.trivyignore` |
| CD fails at SSH step | Verify `EC2_HOST` secret, SSH key, port 22 SG rule |
| Container unhealthy | `make logs` on EC2, check `/health` endpoint |
| ECR push fails | Confirm OIDC role has `ecr:*` permissions |
| Terraform fails | `terraform plan` locally, check state lock in DynamoDB |

## 7. Monitoring

- **GitHub Security tab** — Trivy & Checkov SARIF reports
- **GitHub Actions** — Workflow run history with logs
- **EC2 logs** — `docker logs cicd-app -f`
- **Health endpoint** — `curl http://<EC2_HOST>:5000/health`
