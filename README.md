# 🔒 CI/CD Pipeline with Security Gates

[![CI — Build · Test · Security Scan](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/ci.yml/badge.svg)](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/ci.yml)
[![CD — Deploy to AWS EC2](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/cd.yml/badge.svg)](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/cd.yml)
[![Security Scan — Daily Audit](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/security-scan.yml/badge.svg)](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/security-scan.yml)
[![Terraform](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/terraform.yml/badge.svg)](https://github.com/KaranTomar16/cicd-security-pipeline/actions/workflows/terraform.yml)
[![Python](https://img.shields.io/badge/Python-3.12-blue?logo=python)](https://python.org)
[![Docker](https://img.shields.io/badge/Docker-multi--stage-blue?logo=docker)](https://docker.com)
[![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20ECR-orange?logo=amazon-aws)](https://aws.amazon.com)
[![Terraform](https://img.shields.io/badge/Terraform-1.7-purple?logo=terraform)](https://terraform.io)
[![Trivy](https://img.shields.io/badge/Trivy-Security%20Gate-red?logo=aqua)](https://trivy.dev)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

> **A production-ready, end-to-end CI/CD pipeline on AWS** with automated testing, Trivy-based container vulnerability scanning, GitHub OIDC + IAM secrets management, and automated rollback on failed deployments.

---

## 📋 Table of Contents

1. [Project Overview](#-project-overview)
2. [Architecture](#️-architecture)
3. [Security Gates](#-security-gates)
4. [Project Structure](#-project-structure)
5. [Tech Stack](#-tech-stack)
6. [Quick Start](#-quick-start)
7. [GitHub Secrets Setup](#-github-secrets--variables-setup)
8. [CI/CD Workflows](#-cicd-workflows)
9. [Infrastructure (Terraform)](#️-infrastructure-terraform)
10. [Local Development](#-local-development)
11. [Rollback](#-rollback)
12. [Running Tests](#-running-tests)

---

## 🎯 Project Overview

This project demonstrates a **secure, production-grade CI/CD pipeline** built on AWS that implements:

| Feature | Implementation |
|---------|---------------|
| **Automated Testing** | pytest + coverage, runs on every push/PR |
| **Vulnerability Scanning** | Trivy blocks images with HIGH/CRITICAL CVEs |
| **Static Code Analysis** | Bandit SAST on Python source code |
| **Dependency Auditing** | Safety checks for known CVEs in packages |
| **IaC Security Scan** | Checkov scans Terraform for misconfigurations |
| **Secrets Management** | GitHub OIDC → IAM roles (zero static AWS keys) |
| **Container Registry** | Amazon ECR with immutable tags + lifecycle policy |
| **Zero-Downtime Deploy** | Blue-green swap on EC2 with health verification |
| **Automated Rollback** | Auto-triggered if post-deploy health check fails |
| **Infrastructure as Code** | Terraform: VPC, EC2, ECR, IAM, Security Groups |

---

## 🏗️ Architecture

```
Developer Push
      │
      ▼
 ┌─── GitHub ──────────────────────────────────────────────────┐
 │                                                              │
 │  ci.yml                                                      │
 │  1. pytest (unit tests + coverage)                          │
 │  2. Bandit SAST scan                                         │
 │  3. Docker multi-stage build                                 │
 │  4. ✋ TRIVY SECURITY GATE ─── HIGH/CRITICAL? ──► ❌ STOP  │
 │  5. Push image to ECR (only if gate passes, main only)       │
 │                     │                                        │
 │  cd.yml ←───────────┘                                        │
 │  6. AWS OIDC auth (no static keys)                           │
 │  7. SSH deploy to EC2 (zero-downtime swap)                   │
 │  8. Post-deploy health check ─── fail? ──► rollback.yml     │
 │                                                              │
 │  security-scan.yml (daily 02:00 UTC)                         │
 │  - Trivy on ECR image  → GitHub Security tab                │
 │  - Bandit, Safety, Checkov → artifacts                      │
 └──────────────────────────────────────────────────────────────┘
      │
      ▼
 ┌─── AWS ─────────────────────────────────────────────────────┐
 │  ECR: cicd-security-pipeline (immutable tags)               │
 │  EC2: Ubuntu 22.04 + Docker + Gunicorn (t3.micro)           │
 │  IAM: Least-privilege roles, OIDC federation                │
 │  VPC: Public subnet, restricted security groups              │
 │  S3 + DynamoDB: Terraform remote state + locking            │
 └──────────────────────────────────────────────────────────────┘
```

> 📖 See [docs/architecture.md](docs/architecture.md) for the full Mermaid diagram and component descriptions.

---

## 🔒 Security Gates

The pipeline enforces **4 security gates** that block insecure code from reaching production:

```
Gate 1: 🧪 pytest    — Fails on broken tests
Gate 2: 🔍 Bandit    — Flags dangerous Python patterns (medium+ severity)
Gate 3: 🐳 Trivy     — Blocks container images with HIGH/CRITICAL CVEs  ← Key gate
Gate 4: ❤️ Health    — Triggers auto-rollback if deployed app is unhealthy
```

### Trivy Gate Details

| Setting | Value |
|---------|-------|
| Scanner | [Trivy](https://trivy.dev) by Aqua Security |
| Scope | OS packages + Python libraries |
| Block threshold | `HIGH` and `CRITICAL` severity |
| Exceptions | Documented in `.trivyignore` with justification + expiry |
| Report destination | GitHub Security tab (SARIF format) |
| Daily scan | `security-scan.yml` re-scans ECR image at 02:00 UTC |

---

## 📁 Project Structure

```
cicd-security-pipeline/
│
├── .github/
│   └── workflows/
│       ├── ci.yml              # Build · Test · Trivy Gate · ECR Push
│       ├── cd.yml              # Deploy to EC2 (OIDC auth)
│       ├── rollback.yml        # Manual + auto rollback
│       ├── security-scan.yml   # Daily Trivy/Bandit/Safety/Checkov audit
│       └── terraform.yml       # IaC plan/apply/destroy
│
├── app/
│   ├── __init__.py
│   ├── main.py                 # Flask app (/, /health, /version, /metrics)
│   └── requirements.txt        # Pinned Python dependencies
│
├── tests/
│   ├── conftest.py             # Pytest fixtures
│   └── test_app.py             # Unit + integration tests
│
├── infra/                      # Terraform — AWS infrastructure
│   ├── backend.tf              # S3 + DynamoDB remote state
│   ├── main.tf                 # VPC, EC2, ECR, IAM, OIDC
│   ├── variables.tf
│   ├── outputs.tf
│   └── userdata.sh             # EC2 bootstrap (installs Docker, pulls image)
│
├── scripts/
│   ├── deploy.sh               # Manual deploy to EC2
│   ├── rollback.sh             # Manual rollback
│   ├── health-check.sh         # Retry health check
│   └── ecr-login.sh            # ECR Docker auth helper
│
├── docs/
│   ├── architecture.md         # Architecture diagram + component docs
│   └── runbook.md              # Operational runbook
│
├── Dockerfile                  # Multi-stage production Docker build
├── docker-compose.yml          # Local development
├── Makefile                    # Developer shortcuts
├── trivy.yaml                  # Trivy scan configuration
├── .trivyignore                # CVE exceptions (justified)
├── pytest.ini                  # Pytest configuration
├── .env.example                # Environment variable template
├── .gitignore
├── .dockerignore
└── README.md
```

---

## 🛠️ Tech Stack

| Category | Tool |
|----------|------|
| Language | Python 3.12 |
| Web Framework | Flask 3.0 + Gunicorn |
| Containerization | Docker (multi-stage, non-root) |
| Container Registry | Amazon ECR |
| Compute | Amazon EC2 (Ubuntu 22.04) |
| IaC | Terraform 1.7 |
| CI/CD | GitHub Actions |
| Vulnerability Scanner | Trivy (Aqua Security) |
| SAST | Bandit |
| Dependency Scanner | Safety |
| IaC Scanner | Checkov |
| Secrets | GitHub OIDC → AWS IAM (no static keys) |
| State Backend | S3 + DynamoDB |

---

## 🚀 Quick Start

### Prerequisites

- AWS Account with IAM admin access
- [AWS CLI](https://aws.amazon.com/cli/) configured
- [Terraform](https://terraform.io/downloads) ≥ 1.6
- [Docker](https://docker.com) installed locally
- [Trivy](https://trivy.dev) (optional, for local scanning)

### 1. Clone the Repository

```bash
git clone https://github.com/KaranTomar16/cicd-security-pipeline.git
cd cicd-security-pipeline
```

### 2. Set Up Local Environment

```bash
cp .env.example .env
# Edit .env with your values
```

### 3. Bootstrap AWS Infrastructure

```bash
# Create S3 bucket and DynamoDB table for Terraform state (one-time)
# See commands in infra/backend.tf comments

cd infra/
terraform init
terraform plan
terraform apply
```

### 4. Configure GitHub Secrets

See [GitHub Secrets Setup](#-github-secrets--variables-setup) below.

### 5. Push to Main → Pipeline Runs

```bash
git add .
git commit -m "feat: initial CI/CD pipeline setup"
git push origin main
```

---

## 🔑 GitHub Secrets & Variables Setup

Navigate to your repo → **Settings → Secrets and variables → Actions**

### Repository Secrets (sensitive)

| Secret Name | How to get it |
|-------------|---------------|
| `AWS_OIDC_ROLE_ARN` | `terraform output iam_github_actions_role_arn` |
| `EC2_HOST` | `terraform output ec2_public_dns` |
| `EC2_SSH_KEY` | Contents of your PEM file: `cat ~/.ssh/cicd-deploy-key.pem` |

### Repository Variables (non-sensitive)

| Variable Name | Value |
|---------------|-------|
| `AWS_REGION` | `us-east-1` |
| `ECR_REPOSITORY` | `cicd-security-pipeline` |
| `EC2_USER` | `ubuntu` |

> **No AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY needed.** Authentication uses GitHub OIDC → IAM role federation.

---

## ⚡ CI/CD Workflows

### `ci.yml` — Continuous Integration

**Triggers:** Push / PR to `main`, `develop`

```
Job 1: test          → pytest + Bandit SAST
Job 2: security-gate → Docker build + Trivy scan (blocks on HIGH/CRITICAL)
Job 3: push-to-ecr   → ECR push via OIDC (main only, after gate passes)
```

### `cd.yml` — Continuous Deployment

**Triggers:** `ci.yml` success on `main`, or manual dispatch

```
1. OIDC auth with AWS
2. Pull image from ECR
3. SSH to EC2 → zero-downtime container swap
4. Health check → if fail → trigger rollback.yml
```

### `security-scan.yml` — Daily Security Audit

**Triggers:** Daily at 02:00 UTC, or manual

```
Job 1: trivy-ecr-scan   → scan production ECR image
Job 2: bandit-sast       → static analysis of source
Job 3: dependency-check  → Safety CVE check
Job 4: iac-scan          → Checkov on Terraform
All results → GitHub Security tab (SARIF)
```

### `rollback.yml` — Automated Rollback

**Triggers:** Manual dispatch, or called by `cd.yml` on health-check failure

```
1. Verify rollback image exists in ECR
2. SSH to EC2 → stop current container
3. Start previous image
4. Health check verification
```

### `terraform.yml` — Infrastructure Changes

**Triggers:** Changes to `infra/**`, manual dispatch

```
PR:   fmt → validate → plan (posted as PR comment)
Main: fmt → validate → plan → apply
```

---

## 🏗️ Infrastructure (Terraform)

Resources created:

| Resource | Details |
|----------|---------|
| VPC | `10.0.0.0/16` with public subnet |
| EC2 | Ubuntu 22.04, t3.micro, IMDSv2 enforced, encrypted EBS |
| ECR | Immutable tags, scan on push, lifecycle (keep last 10) |
| IAM (EC2) | `AmazonEC2ContainerRegistryReadOnly` + `AmazonSSMManagedInstanceCore` |
| IAM (GH Actions) | OIDC role with minimal ECR permissions |
| Security Group | Port 5000 (app) + 22 (SSH — restrict in production!) |

---

## 💻 Local Development

```bash
# Build and run with Docker Compose
make up

# Run tests
make test

# Security scan (requires Trivy installed)
make scan

# Run Bandit SAST
make lint

# All shortcuts
make help
```

---

## 🔄 Rollback

### Via GitHub Actions (recommended)

1. Go to **Actions → Rollback — Revert to Previous Version**
2. Click **Run workflow**
3. Enter the git SHA to roll back to
4. Enter a reason (for audit trail)

### Via CLI

```bash
# List available ECR image tags
aws ecr list-images --repository-name cicd-security-pipeline \
  --query 'imageIds[*].imageTag' --output table

# Roll back to a specific SHA
make rollback VERSION=abc1234
```

---

## 🧪 Running Tests

```bash
# Install dependencies
pip install -r app/requirements.txt

# Run all tests with coverage
make test

# CI mode (XML reports)
make test-ci

# Individual test
pytest tests/test_app.py::TestHealthEndpoint -v
```

---

## 📖 Documentation

| Doc | Description |
|-----|-------------|
| [Architecture](docs/architecture.md) | System diagram, component descriptions, data flow |
| [Runbook](docs/runbook.md) | First-time setup, deployment, rollback, troubleshooting |
| [.env.example](.env.example) | All environment variable descriptions |

---

## 👨‍💻 Author

**Karan Tomar**
- GitHub: [@KaranTomar16](https://github.com/KaranTomar16)
- Role: DevOps & Cloud Engineer

---

## 📄 License

This project is licensed under the MIT License.
