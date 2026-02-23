# ============================================================
# Multi-stage Dockerfile — CI/CD Security Pipeline Demo App
# ============================================================

# ---------- Stage 1: Builder ----------
FROM python:3.12-slim AS builder

WORKDIR /build

# Install dependencies into a prefix dir so we can copy them cleanly
COPY app/requirements.txt .
RUN pip install --upgrade pip \
    && pip install --no-cache-dir --prefix=/install -r requirements.txt


# ---------- Stage 2: Production ----------
FROM python:3.12-slim AS production

LABEL maintainer="devops@example.com"
LABEL org.opencontainers.image.title="cicd-security-pipeline"
LABEL org.opencontainers.image.description="Demo app for CI/CD Security Pipeline project"
LABEL org.opencontainers.image.source="https://github.com/KaranTomar16/cicd-security-pipeline"

# Security: run as non-root user
RUN groupadd --gid 1001 appgroup \
    && useradd  --uid 1001 --gid appgroup --no-create-home appuser

WORKDIR /app

# Copy installed packages from builder
COPY --from=builder /install /usr/local

# Copy application code
COPY app/ .

# Ensure non-root ownership
RUN chown -R appuser:appgroup /app

USER appuser

# Build-time metadata (injected by GitHub Actions)
ARG APP_VERSION=1.0.0
ARG GIT_COMMIT=unknown
ARG BUILD_DATE=unknown
ENV APP_VERSION=${APP_VERSION}
ENV GIT_COMMIT=${GIT_COMMIT}
ENV BUILD_DATE=${BUILD_DATE}
ENV APP_ENV=production
ENV PORT=5000

EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:5000/health')" || exit 1

# Use gunicorn for production
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--threads", "4", \
     "--timeout", "60", "--access-logfile", "-", "--error-logfile", "-", "main:create_app()"]
