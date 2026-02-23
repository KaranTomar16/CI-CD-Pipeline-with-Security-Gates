"""Unit and integration tests for the Flask application."""

import json
import pytest


class TestIndexEndpoint:
    def test_returns_200(self, client):
        response = client.get("/")
        assert response.status_code == 200

    def test_returns_json(self, client):
        response = client.get("/")
        data = json.loads(response.data)
        assert data["service"] == "cicd-security-pipeline"
        assert "version" in data
        assert "environment" in data
        assert data["status"] == "running"
        assert "timestamp" in data


class TestHealthEndpoint:
    def test_returns_200(self, client):
        response = client.get("/health")
        assert response.status_code == 200

    def test_status_is_healthy(self, client):
        response = client.get("/health")
        data = json.loads(response.data)
        assert data["status"] == "healthy"

    def test_contains_uptime(self, client):
        response = client.get("/health")
        data = json.loads(response.data)
        assert "uptime_seconds" in data
        assert isinstance(data["uptime_seconds"], int)

    def test_contains_checks(self, client):
        response = client.get("/health")
        data = json.loads(response.data)
        assert "checks" in data
        assert data["checks"]["app"] == "ok"


class TestVersionEndpoint:
    def test_returns_200(self, client):
        response = client.get("/version")
        assert response.status_code == 200

    def test_returns_version_fields(self, client):
        response = client.get("/version")
        data = json.loads(response.data)
        assert "version" in data
        assert "build_date" in data
        assert "git_commit" in data
        assert "environment" in data


class TestMetricsEndpoint:
    def test_returns_200(self, client):
        response = client.get("/metrics")
        assert response.status_code == 200

    def test_content_type_is_text(self, client):
        response = client.get("/metrics")
        assert "text/plain" in response.content_type

    def test_contains_uptime_metric(self, client):
        response = client.get("/metrics")
        assert b"app_uptime_seconds" in response.data


class TestNotFound:
    def test_unknown_route_returns_404(self, client):
        response = client.get("/does-not-exist")
        assert response.status_code == 404
