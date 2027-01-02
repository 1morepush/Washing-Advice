"""What every request and answer goes through: a size limit and plain headers."""

from __future__ import annotations

import asyncio
from collections.abc import Iterator

import httpx
import pytest
from fastapi import FastAPI, Request
from fastapi.testclient import TestClient
from starlette.types import Message, Receive, Scope, Send
from uvicorn.middleware.proxy_headers import ProxyHeadersMiddleware

from app.config import Settings
from app.core.http_guard import BodyLimit
from app.core.request_limit import client_key
from app.main import create_app
from app.services.ai.gemini_errors import gemini_error_reason

MB = 1024 * 1024
ORIGIN = {"Origin": "https://1morepush.github.io"}


def chunks(count: int) -> Iterator[bytes]:
    """A body sent without saying how long it is."""
    for _ in range(count):
        yield b"x" * MB


class TestBodyLimit:
    def test_a_declared_length_over_the_limit_is_refused(self, client: TestClient) -> None:
        response = client.post("/v1/sync", content=b"x" * (16 * MB + 1), headers=ORIGIN)

        assert response.status_code == 413
        assert response.json()["error"] == "payload_too_large"
        # Without this the app's page is told only that the request failed.
        assert response.headers["access-control-allow-origin"] == ORIGIN["Origin"]

    def test_an_undeclared_length_is_counted(self, client: TestClient) -> None:
        # A garment scan is open to anybody, so this needs no token.
        response = client.post(
            "/v1/chat/ask",
            content=chunks(17),
            headers={"Content-Type": "application/json"},
        )

        assert response.status_code == 413
        assert response.json()["error"] == "payload_too_large"

    def test_an_undeclared_form_is_counted_too(self, client: TestClient) -> None:
        def form() -> Iterator[bytes]:
            yield (
                b'--b\r\nContent-Disposition: form-data; name="image"; filename="a.jpg"\r\n'
                b"Content-Type: image/jpeg\r\n\r\n"
            )
            yield from chunks(53)

        response = client.post(
            "/v1/image/cutout",
            content=form(),
            headers={"Content-Type": "multipart/form-data; boundary=b"},
        )

        assert response.status_code == 413

    def test_the_largest_scan_the_settings_allow_gets_through(self, client: TestClient) -> None:
        settings = Settings()
        photo = b"\xff\xd8\xff" + b"x" * (settings.max_image_bytes - 3)
        response = client.post(
            "/v1/scan/garment",
            files=[
                ("images", (f"{i}.jpg", photo, "image/jpeg"))
                for i in range(settings.max_images_per_request)
            ],
        )

        assert response.status_code != 413

    def test_the_limits_follow_the_settings(self) -> None:
        sizes = BodyLimit.sizes(Settings(max_image_bytes=20 * MB, max_images_per_request=10))

        assert sizes == {"form_bytes": 204 * MB, "other_bytes": 40 * MB}

    def test_an_endpoint_still_reads_in_pieces(self) -> None:
        # A photograph upload waits its turn before it takes the body in, which
        # only helps if nothing in front has already done so.
        # Driven by hand: the test client joins a body up before sending it.
        arriving = iter([{"type": "http.request", "body": b"abc", "more_body": True}] * 9)
        pulled = 0
        statuses: list[int] = []

        async def receive() -> Message:
            nonlocal pulled
            pulled += 1
            return next(arriving)

        async def send(message: Message) -> None:
            if message["type"] == "http.response.start":
                statuses.append(message["status"])

        async def endpoint(scope: Scope, receive: Receive, send: Send) -> None:
            assert pulled == 0
            await receive()
            assert pulled == 1
            while True:
                await receive()

        guard = BodyLimit(endpoint, form_bytes=0, other_bytes=10)
        asyncio.run(guard({"type": "http", "headers": []}, receive, send))

        # Three pieces fit in ten bytes and the fourth does not; no more are read.
        assert pulled == 4
        assert statuses == [413]


def test_every_answer_has_the_security_headers(client: TestClient) -> None:
    for path in ("/v1/health", "/nothing-here"):
        response = client.get(path)
        assert response.headers["x-content-type-options"] == "nosniff"
        assert response.headers["referrer-policy"] == "no-referrer"
        assert response.headers["x-frame-options"] == "DENY"


class TestWhoIsAskingBehindAProxy:
    """uvicorn's own rule and ours, together, since the answer is made by both."""

    @staticmethod
    def _key(headers: dict[str, str], *, peer: str, trust: bool = False) -> str:
        app = FastAPI()

        @app.get("/")
        def who(request: Request) -> str:
            return client_key(request, trust_forwarded_for=trust)

        # "127.0.0.1" is uvicorn's default.
        wrapped = ProxyHeadersMiddleware(app, trusted_hosts="127.0.0.1")
        return str(TestClient(wrapped, client=(peer, 1)).get("/", headers=headers).json())

    def test_two_devices_behind_tailscale_serve_are_two_clients(self) -> None:
        # Serve connects from this machine and sets the header itself.
        phone = self._key({"X-Forwarded-For": "100.64.0.1"}, peer="127.0.0.1")
        laptop = self._key({"X-Forwarded-For": "100.64.0.2"}, peer="127.0.0.1")

        assert (phone, laptop) == ("100.64.0.1", "100.64.0.2")

    def test_a_direct_caller_cannot_choose(self) -> None:
        forged = {"X-Forwarded-For": "1.1.1.1", "CF-Connecting-IP": "2.2.2.2"}

        assert self._key(forged, peer="192.168.1.9") == "192.168.1.9"

    def test_on_render_only_the_edges_header_counts(self) -> None:
        headers = {"X-Forwarded-For": "1.1.1.1, 203.0.113.7", "CF-Connecting-IP": "203.0.113.7"}

        assert self._key(headers, peer="10.0.0.1", trust=True) == "203.0.113.7"
        # Nothing from the edge: the forged address is still not used.
        assert self._key({"X-Forwarded-For": "1.1.1.1"}, peer="10.0.0.1", trust=True) == "10.0.0.1"


class TestTheGeminiKeyStaysPut:
    KEY = "AIza-not-a-real-key"

    def test_it_is_trimmed_and_out_of_repr(self) -> None:
        settings = Settings(gemini_api_key=f" {self.KEY}\n")

        assert settings.gemini_api_key == self.KEY
        assert self.KEY not in repr(settings)

    def test_a_key_that_cannot_be_sent_is_not_quoted_back(
        self, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        # The HTTP client's own message is "Illegal header value b'<the key>'".
        from tests.conftest import reset_wiring

        monkeypatch.setenv("GEMINI_API_KEY", f"{self.KEY}\nx")
        monkeypatch.setenv("VISION_PROVIDER", "gemini")

        def refuse(request: httpx.Request) -> httpx.Response:
            raise httpx.LocalProtocolError(f"Illegal header value b'{self.KEY}'")

        monkeypatch.setattr(
            httpx.AsyncHTTPTransport,
            "handle_async_request",
            lambda _, request: refuse(request),
        )
        reset_wiring()
        response = TestClient(create_app()).post(
            "/v1/machine/washer", json={"brand": "Bosch", "model": "WAT28400"}
        )

        assert response.status_code == 503
        assert "LocalProtocolError" in response.text
        assert self.KEY not in response.text

    def test_googles_message_loses_the_key(self) -> None:
        response = httpx.Response(
            403,
            json={"error": {"message": f"Consumer 'api_key:{self.KEY}' has been suspended."}},
        )

        assert gemini_error_reason(response) == ": Consumer '[key]' has been suspended."
