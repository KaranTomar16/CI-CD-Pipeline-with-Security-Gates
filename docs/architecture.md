# Architecture — CI/CD Security Pipeline

## Overview

This document describes the architecture of the end-to-end CI/CD pipeline with security gates deployed on AWS.

## Architecture Diagram

```mermaid
flowchart TD
    Dev["👨‍💻 Developer\nPush / PR"]

    subgraph GH["GitHub"]
        Repo["Repository\n(Source Code)"]
        CI["ci.yml\nBuild · Test · Scan"]
        CD["cd.yml\nDeploy"]
        Rollback["rollback.yml\nAuto-Rollback"]
        SecScan["security-scan.yml\nDaily Audit"]
        TF["terraform.yml\nInfra Plan/Apply"]
        SecTab["GitHub Security Tab\n(SARIF Reports)"]
        Secrets["GitHub Secrets\n& Variables"]
    end

    subgraph AWS["AWS Cloud"]
        OIDC["IAM OIDC Provider\n(No static keys)"]
        ECR["Amazon ECR\n(Container Registry)"]
        EC2["Amazon EC2\n(Ubuntu + Docker)"]
        IAM["IAM Roles\n(EC2 + GH Actions)"]
        S3["S3\n(Terraform State)"]
        DDB["DynamoDB\n(State Lock)"]
        subgraph VPC["VPC (10.0.0.0/16)"]
            SG["Security Group\nPort 5000 + SSH"]
            App["cicd-app Container\nFlask + Gunicorn"]
        end
    end

    Dev -->|git push| Repo
    Repo --> CI

    CI -->|"1. pytest + coverage"| CI
    CI -->|"2. Bandit SAST"| CI
    CI -->|"3. Build Docker image"| CI
    CI -->|"4. Trivy SECURITY GATE\n(blocks HIGH/CRITICAL)"| CI
    CI -->|SARIF| SecTab
    CI -->|"5. Push image (main only)"| ECR

    CI -->|triggers on success| CD
    CD --> Secrets
    Secrets --> OIDC
    OIDC --> IAM
    IAM -->|pull image| ECR
    CD -->|SSH deploy| EC2
    EC2 --> App
    CD -->|health check fails| Rollback
    Rollback -->|pull previous tag| ECR
    Rollback -->|SSH swap| EC2

    SecScan -->|daily 02:00 UTC| ECR
    SecScan --> SecTab

    TF --> OIDC
    TF --> S3
    TF --> DDB
    TF -->|creates| EC2
    TF -->|creates| ECR
    TF -->|creates| IAM
```

## Components

| Component | Technology | Purpose |
|-----------|-----------|---------|
| Source Control | GitHub | Version control, PR workflow |
| CI Pipeline | GitHub Actions | Build, test, security gate |
| Container Registry | Amazon ECR | Immutable image storage |
| Compute | Amazon EC2 (t3.micro) | Runs application container |
| Container Runtime | Docker + Gunicorn | Application execution |
| Vulnerability Scanner | Trivy | Block HIGH/CRITICAL CVEs |
| SAST | Bandit | Python source code analysis |
| Dep Scanner | Safety / Checkov | Package + IaC CVE check |
| Secrets | GitHub Secrets + IAM OIDC | No static AWS credentials |
| Infrastructure | Terraform | IaC for all AWS resources |
| State Backend | S3 + DynamoDB | Remote, locked Terraform state |

## Security Gates

```
Developer Push
     │
     ▼
 [pytest] ──fail──► ❌ Pipeline blocked
     │
     ▼
 [Bandit SAST] ──────────────────────── report only
     │
     ▼
 [Docker Build]
     │
     ▼
 [Trivy Scan] ──HIGH/CRITICAL found──► ❌ Image NOT pushed
     │ clean
     ▼
 [ECR Push] (main branch only)
     │
     ▼
 [SSH Deploy to EC2]
     │
     ▼
 [Health Check] ──fail──► 🔄 Auto-Rollback triggered
     │ pass
     ▼
 ✅ Deployment Complete
```

## Data Flow

1. Developer pushes code → GitHub triggers `ci.yml`
2. Tests run → Bandit scans source → Docker image built
3. **Trivy scans** image → if HIGH/CRITICAL CVEs found → pipeline fails, image never pushed
4. Clean image pushed to ECR with immutable tag `<git-sha>`
5. `cd.yml` SSHs to EC2 → pulls image from ECR (using EC2 IAM role) → starts container
6. Health check verified → if fails → `rollback.yml` pulls previous SHA tag and swaps
7. Daily `security-scan.yml` audits ECR image + source + IaC → SARIF uploaded to GitHub Security tab
