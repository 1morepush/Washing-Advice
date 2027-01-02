from __future__ import annotations

import asyncio

from starlette.types import Message

from app.main import RequestBodyLimitMiddleware


def test_body_limit_rejects_chunked_upload_before_calling_app() -> None:
    called = False
    sent: list[Message] = []

    async def downstream(scope, receive, send):
        nonlocal called
        called = True

    chunks = iter(
        [
            {"type": "http.request", "body": b"1234", "more_body": True},
            {"type": "http.request", "body": b"5678", "more_body": False},
        ]
    )

    async def receive():
        return next(chunks)

    async def send(message: Message) -> None:
        sent.append(message)

    asyncio.run(
        RequestBodyLimitMiddleware(downstream, maximum=7)(
            {"type": "http", "headers": [], "method": "POST", "path": "/"},
            receive,
            send,
        )
    )

    assert not called
    assert sent[0]["status"] == 413


def test_main_responses_have_security_headers_and_no_api_docs(client) -> None:
    response = client.get("/v1/health")
    assert response.headers["x-content-type-options"] == "nosniff"
    assert response.headers["referrer-policy"] == "no-referrer"
    assert response.headers["x-frame-options"] == "DENY"
    assert client.get("/docs").status_code == 404
    assert client.get("/openapi.json").status_code == 404
