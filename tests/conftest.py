"""Pytest configuration and shared fixtures."""

import pytest
from app.main import create_app


@pytest.fixture()
def app():
    """Create application configured for testing."""
    application = create_app()
    application.config.update(
        {
            "TESTING": True,
        }
    )
    yield application


@pytest.fixture()
def client(app):
    """Test client for the Flask application."""
    return app.test_client()
