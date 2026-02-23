<!-- docs/security-gates.md -->
# Security Gates — Detailed Reference

## Overview

The pipeline enforces four automatic security checkpoints. Any gate failure stops the pipeline — the code or image never reaches the next stage.

---

## Gate 1 — pytest (Unit Tests)

**File:** `ci.yml` → `test` job  
**Triggers:** Every push and PR to `main` / `develop`

Runs `pytest tests/` with coverage. Any test failure exits with code 1 and blocks the `security-gate` job.

```bash
# Run locally
make test
```

---

## Gate 2 — Bandit SAST

**File:** `ci.yml` → `test` job (non-blocking in CI, reviewed in security-scan.yml)

Bandit scans Python source for dangerous patterns: hardcoded secrets, use of `eval()`, insecure `subprocess` calls, SQL injection risks, weak cryptography.

```bash
# Run locally
make lint
```

Reports uploaded as artifacts and are reviewed in the daily `security-scan.yml`.

---

## Gate 3 — Trivy Container Scan ⭐ Primary Gate

**File:** `ci.yml` → `security-gate` job  
**Exit code:** `1` on `HIGH` or `CRITICAL` findings → **image is never pushed to ECR**

### What Trivy scans
- OS packages (apt) in the container base image
- Python packages in site-packages
- Matches against NVD, GitHub Advisory, and OS distro advisories

### CVE Exception Process

If a CVE must be excepted:

1. Research the CVE and confirm it doesn't affect your use case
2. Add to `.trivyignore` with:
   - CVE ID
   - Expiry date (max 90 days)
   - Written justification
3. Open a PR — get peer review
4. Schedule calendar reminder for expiry review

```
# .trivyignore example
CVE-2023-38545  # [EXPIRES: 2025-06-01] libcurl SOCKS5 overflow - not reachable in our network topology
```

### Reports
- **SARIF** uploaded to GitHub Security tab after every run (even on failure)
- **Daily** re-scan via `security-scan.yml` catches new CVEs in existing images

---

## Gate 4 — Post-Deploy Health Check

**File:** `cd.yml` → final step  
**Script:** `scripts/health-check.sh`

After the container starts on EC2, the pipeline calls `/health` up to 10 times with 5-second retries.

**On failure:**
1. `rollback.yml` is automatically triggered via `workflow_dispatch`
2. The previous image SHA is pulled from ECR
3. Container is swapped back
4. Health check re-verified on rollback

---

## Daily Security Audit (Non-Blocking)

**File:** `security-scan.yml` — runs at 02:00 UTC

| Scanner | Target | Output |
|---------|--------|--------|
| Trivy | ECR production image | SARIF → GitHub Security tab |
| Bandit | Python source code | JSON artifact |
| Safety | `requirements.txt` | JSON artifact |
| Checkov | Terraform `infra/` | SARIF → GitHub Security tab |

These scans don't block deployment but provide ongoing visibility into the security posture of production.
