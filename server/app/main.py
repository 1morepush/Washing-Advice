"""The application.

    uv run uvicorn app.main:app --reload

Starts with an empty environment: the default provider is the deterministic
fake, so the service is runnable and its whole test suite passes without
credentials. A service that cannot start without a billing account is a service
nobody can contribute to.
"""

from __future__ import annotations

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.api.v1.dependencies import close_providers
from app.api.v1.router import api_router
from app.config import get_settings
from app.core.errors import install_error_handlers
from app.core.request_limit import cutout_limiter_from_settings, limiter_from_settings

logger = logging.getLogger(__name__)

# Large enough for six compressed phone photos and multipart framing, while
# small enough that an unauthenticated request cannot make the server buffer
# arbitrary data before the endpoint's per-image checks run.
MAX_REQUEST_BODY_BYTES = 52 * 1024 * 1024


class RequestBodyLimitMiddleware:
    """Reject oversized bodies before Starlette's JSON/multipart parsers buffer them."""

    def __init__(self, app: ASGIApp, maximum: int = MAX_REQUEST_BODY_BYTES) -> None:
        self.app = app
        self.maximum = maximum

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        headers = dict(scope.get("headers", []))
        raw_length = headers.get(b"content-length")
        if raw_length:
            try:
                if int(raw_length) > self.maximum:
                    await self._too_large(send)
                    return
            except ValueError:
                await self._bad_length(send)
                return

        body = bytearray()
        more_body = True
        while more_body:
            message = await receive()
            if message["type"] == "http.disconnect":
                return
            chunk = message.get("body", b"")
            if len(body) + len(chunk) > self.maximum:
                await self._too_large(send)
                return
            body.extend(chunk)
            more_body = message.get("more_body", False)

        sent = False

        async def replay() -> Message:
            nonlocal sent
            if sent:
                return {"type": "http.request", "body": b"", "more_body": False}
            sent = True
            return {"type": "http.request", "body": bytes(body), "more_body": False}

        await self.app(scope, replay, send)

    async def _too_large(self, send: Send) -> None:
        body = b'{"error":"payload_too_large","detail":"Request body is too large."}'
        await send(
            {
                "type": "http.response.start",
                "status": 413,
                "headers": [
                    (b"content-type", b"application/json"),
                    (b"content-length", str(len(body)).encode()),
                ],
            }
        )
        await send({"type": "http.response.body", "body": body})

    async def _bad_length(self, send: Send) -> None:
        body = b'{"error":"invalid_request","detail":"Invalid Content-Length."}'
        await send(
            {
                "type": "http.response.start",
                "status": 400,
                "headers": [
                    (b"content-type", b"application/json"),
                    (b"content-length", str(len(body)).encode()),
                ],
            }
        )
        await send({"type": "http.response.body", "body": body})


class SecurityHeadersMiddleware:
    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        async def add_headers(message: Message) -> None:
            if message["type"] == "http.response.start":
                headers = list(message.get("headers", []))
                headers.extend(
                    [
                        (b"x-content-type-options", b"nosniff"),
                        (b"referrer-policy", b"no-referrer"),
                        (b"x-frame-options", b"DENY"),
                        (b"permissions-policy", b"camera=(), microphone=(), geolocation=()"),
                    ]
                )
                message["headers"] = headers
            await send(message)

        await self.app(scope, receive, add_headers)


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    settings = get_settings()

    # Logs which provider is live and whether a credential is present — never
    # the credential itself. `describe()` exists precisely so nobody reaches for
    # the settings object here and logs the key by accident.
    logger.info("starting with %s", settings.describe())

    yield

    # Providers hold a connection pool for their lifetime; release it rather
    # than leaving sockets to be reaped.
    await close_providers()


def create_app() -> FastAPI:
    app = FastAPI(
        title="Washing Advice — perception layer",
        version="0.1.0",
        description=(
            "Turns photographs into confident facts about clothing. Makes no "
            "laundry decisions: every judgement about how to treat a garment "
            "lives in the wardrobe_core domain package, which the app calls "
            "with these results."
        ),
        lifespan=lifespan,
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
    )

    # The app is a browser page (a GitHub Pages PWA) calling this API from a
    # different origin, so without this every request is blocked by the
    # browser before it ever reaches a route.
    app.add_middleware(
        CORSMiddleware,
        allow_origins=get_settings().cors_origins,
        allow_origin_regex=r"http://localhost(:\d+)?",
        allow_methods=["*"],
        allow_headers=["*"],
    )
    app.add_middleware(SecurityHeadersMiddleware)
    app.add_middleware(RequestBodyLimitMiddleware)

    install_error_handlers(app)
    app.state.request_limiter = limiter_from_settings()
    app.state.cutout_limiter = cutout_limiter_from_settings()
    app.include_router(api_router)

    return app


app = create_app()
