"""
CI/CD Security Pipeline - Flask Demo Application
Production-ready Flask app with health, version, and metrics endpoints.
"""

import os
import time
import logging
from datetime import datetime
from flask import Flask, jsonify, request

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s — %(message)s",
)
logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# App factory
# ---------------------------------------------------------------------------
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
APP_ENV     = os.getenv("APP_ENV", "production")
START_TIME  = time.time()


def create_app() -> Flask:
    """Application factory."""
    app = Flask(__name__)

    # ----- routes -----------------------------------------------------------

    @app.route("/")
    def index():
        """Root endpoint — basic service info."""
        return jsonify(
            {
                "service": "cicd-security-pipeline",
                "version": APP_VERSION,
                "environment": APP_ENV,
                "status": "running",
                "timestamp": datetime.utcnow().isoformat() + "Z",
            }
        )

    @app.route("/health")
    def health():
        """
        Health check endpoint used by the deployment pipeline.
        Returns 200 when the service is healthy, 503 otherwise.
        """
        uptime_seconds = int(time.time() - START_TIME)
        return jsonify(
            {
                "status": "healthy",
                "uptime_seconds": uptime_seconds,
                "version": APP_VERSION,
                "environment": APP_ENV,
                "checks": {
                    "app": "ok",
                },
            }
        )

    @app.route("/version")
    def version():
        """Return version metadata."""
        return jsonify(
            {
                "version": APP_VERSION,
                "build_date": os.getenv("BUILD_DATE", "unknown"),
                "git_commit": os.getenv("GIT_COMMIT", "unknown"),
                "environment": APP_ENV,
            }
        )

    @app.route("/metrics")
    def metrics():
        """Lightweight Prometheus-style text metrics (no extra dep)."""
        uptime = int(time.time() - START_TIME)
        body = (
            f"# HELP app_uptime_seconds Total uptime in seconds\n"
            f"# TYPE app_uptime_seconds gauge\n"
            f'app_uptime_seconds{{version="{APP_VERSION}",env="{APP_ENV}"}} {uptime}\n'
        )
        return body, 200, {"Content-Type": "text/plain; version=0.0.4"}

    # ----- Request logging --------------------------------------------------
    @app.before_request
    def log_request():
        logger.info(
            "REQ  %s %s — IP: %s",
            request.method,
            request.path,
            request.remote_addr,
        )

    @app.after_request
    def log_response(response):
        logger.info(
            "RESP %s %s — %d",
            request.method,
            request.path,
            response.status_code,
        )
        return response

    return app


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    port = int(os.getenv("PORT", 5000))
    debug = APP_ENV == "development"
    app = create_app()
    logger.info("Starting app on port %d (debug=%s)", port, debug)
    app.run(host="0.0.0.0", port=port, debug=debug)
