"""Cross-origin access for the browser-hosted app.

The app is a GitHub Pages page calling this API from a different origin, so
without the right CORS headers every request is blocked by the browser
before it reaches a route — this never shows up as a server-side failure the
test suite would otherwise catch.
"""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from app.api.v1.dependencies import reset_wiring
from app.main import create_app


class TestAllowedOrigins:
    def test_the_configured_pages_origin_is_allowed(self) -> None:
        reset_wiring()
        client = TestClient(create_app())

        response = client.get("/v1/health", headers={"Origin": "https://1morepush.github.io"})

        assert response.headers["access-control-allow-origin"] == "https://1morepush.github.io"

    def test_local_development_is_always_allowed(self) -> None:
        reset_wiring()
        client = TestClient(create_app())

        response = client.get("/v1/health", headers={"Origin": "http://localhost:5173"})

        assert response.headers["access-control-allow-origin"] == "http://localhost:5173"

    def test_an_unrelated_origin_is_not_allowed(self) -> None:
        reset_wiring()
        client = TestClient(create_app())

        response = client.get("/v1/health", headers={"Origin": "https://evil.example"})

        assert "access-control-allow-origin" not in response.headers

    def test_extra_origins_can_be_configured(self, monkeypatch: pytest.MonkeyPatch) -> None:
        monkeypatch.setenv(
            "CORS_ALLOWED_ORIGINS", "https://1morepush.github.io,https://example.com"
        )
        reset_wiring()
        client = TestClient(create_app())

        response = client.get("/v1/health", headers={"Origin": "https://example.com"})

        assert response.headers["access-control-allow-origin"] == "https://example.com"
        reset_wiring()


class TestSyncFromThePage:
    """What the browser asks before the page may move photographs.

    The same answers serve a hosted server and one at home behind Tailscale
    Serve, which passes requests through without changing them.
    """

    PAGE = "https://1morepush.github.io"

    def test_every_request_the_app_makes_is_allowed(self) -> None:
        reset_wiring()
        client = TestClient(create_app())
        asked = {
            "GET": "authorization",
            "POST": "authorization,content-type",
            "PUT": "authorization,content-type,if-match,if-none-match,x-content-sha256",
            "DELETE": "authorization,if-match",
        }

        for method, headers in asked.items():
            response = client.options(
                "/v1/sync/images/tee-front",
                headers={
                    "Origin": self.PAGE,
                    "Access-Control-Request-Method": method,
                    "Access-Control-Request-Headers": headers,
                    # Asked of a server on a private address, by some browsers.
                    "Access-Control-Request-Private-Network": "true",
                },
            )
            assert response.status_code == 200, method
            assert response.headers["access-control-allow-origin"] == self.PAGE
            assert method in response.headers["access-control-allow-methods"]
            assert response.headers["access-control-allow-private-network"] == "true"
            allowed = response.headers["access-control-allow-headers"].lower()
            assert set(headers.split(",")) <= {name.strip() for name in allowed.split(",")}

    def test_another_page_is_refused_a_server_at_home(self) -> None:
        reset_wiring()
        client = TestClient(create_app())
        response = client.options(
            "/v1/sync",
            headers={
                "Origin": "https://evil.example",
                "Access-Control-Request-Method": "GET",
                "Access-Control-Request-Private-Network": "true",
            },
        )
        assert response.status_code == 400
        assert "access-control-allow-origin" not in response.headers

    def test_the_page_can_read_how_long_to_wait(self, monkeypatch: pytest.MonkeyPatch) -> None:
        monkeypatch.setenv("SYNC_DB_PATH", ":memory:")
        monkeypatch.setenv("SYNC_RATE_LIMIT_PER_MINUTE", "1")
        reset_wiring()
        headers = {"Origin": self.PAGE, "Authorization": "Bearer " + "a" * 40}
        with TestClient(create_app()) as client:
            client.get("/v1/sync", headers=headers)
            refused = client.get("/v1/sync", headers=headers)
        reset_wiring()

        assert refused.status_code == 429
        assert int(refused.headers["retry-after"]) > 0
        assert "retry-after" in refused.headers["access-control-expose-headers"].lower()
        # And the refusal itself reaches the page, rather than a network error.
        assert refused.headers["access-control-allow-origin"] == self.PAGE
