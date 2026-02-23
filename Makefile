# ============================================================
# Makefile — CI/CD Security Pipeline Developer Shortcuts
# ============================================================

.PHONY: help build test lint scan deploy rollback clean logs

IMAGE_NAME   ?= cicd-security-pipeline
IMAGE_TAG    ?= local
CONTAINER    ?= cicd-app
PORT         ?= 5000

# ─── Help ────────────────────────────────────────────────────
help: ## Show this help message
	@echo ""
	@echo "  CI/CD Security Pipeline — Makefile Commands"
	@echo "  ─────────────────────────────────────────────"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'
	@echo ""

# ─── Development ─────────────────────────────────────────────
install: ## Install Python dependencies locally
	pip install -r app/requirements.txt

run: ## Run the app locally (not in Docker)
	APP_ENV=development python app/main.py

# ─── Docker ──────────────────────────────────────────────────
build: ## Build Docker image
	docker build \
		--build-arg APP_VERSION=$(IMAGE_TAG) \
		--build-arg GIT_COMMIT=$(shell git rev-parse --short HEAD 2>/dev/null || echo "local") \
		--build-arg BUILD_DATE=$(shell date -u +"%Y-%m-%dT%H:%M:%SZ") \
		-t $(IMAGE_NAME):$(IMAGE_TAG) .

up: build ## Build and start with docker-compose
	docker-compose up -d
	@echo "App running at http://localhost:$(PORT)"

down: ## Stop docker-compose services
	docker-compose down

logs: ## Tail container logs
	docker logs -f $(CONTAINER)

# ─── Testing ─────────────────────────────────────────────────
test: ## Run unit tests with coverage report
	pytest tests/ -v \
		--cov=app \
		--cov-report=term-missing \
		--cov-report=html:htmlcov \
		--tb=short

test-ci: ## Run tests in CI mode (no color, xml report)
	pytest tests/ \
		--cov=app \
		--cov-report=xml \
		--junitxml=test-results.xml \
		-q

# ─── Security / Linting ──────────────────────────────────────
lint: ## Run bandit static analysis on source code
	bandit -r app/ -ll -f txt

safety-check: ## Check dependencies for known vulnerabilities
	safety check -r app/requirements.txt

scan: build ## Run Trivy vulnerability scan on local image
	trivy image \
		--exit-code 1 \
		--severity HIGH,CRITICAL \
		--format table \
		$(IMAGE_NAME):$(IMAGE_TAG)

scan-json: build ## Run Trivy scan and output JSON report
	trivy image \
		--exit-code 0 \
		--severity HIGH,CRITICAL \
		--format json \
		--output trivy-results.json \
		$(IMAGE_NAME):$(IMAGE_TAG)
	@echo "Report saved to trivy-results.json"

# ─── Infrastructure ──────────────────────────────────────────
tf-init: ## Terraform init
	cd infra && terraform init

tf-plan: ## Terraform plan
	cd infra && terraform plan

tf-apply: ## Terraform apply (requires confirmation)
	cd infra && terraform apply

tf-destroy: ## Terraform destroy (requires confirmation)
	cd infra && terraform destroy

# ─── Deployment (against real EC2 — requires .env) ───────────
deploy: ## Deploy latest image to EC2 (requires EC2_HOST, EC2_USER, EC2_SSH_KEY_PATH)
	@bash scripts/deploy.sh

rollback: ## Roll back to previous image on EC2
	@bash scripts/rollback.sh $(VERSION)

health: ## Run health check against deployed EC2 instance
	@bash scripts/health-check.sh

# ─── Cleanup ─────────────────────────────────────────────────
clean: ## Remove local image, containers, and test artifacts
	docker-compose down --remove-orphans 2>/dev/null || true
	docker rmi $(IMAGE_NAME):$(IMAGE_TAG) 2>/dev/null || true
	rm -rf htmlcov/ .coverage* coverage.xml test-results.xml \
		trivy-results.json bandit-report.json
	find . -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true
