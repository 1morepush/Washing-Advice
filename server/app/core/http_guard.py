"""What applies to every request and every answer, whichever endpoint it is for.

Both are plain ASGI middleware rather than FastAPI's `BaseHTTPMiddleware`, which
would hold streamed answers (the stain and chat replies) and hide a dropped
connection from the endpoint.
"""

from __future__ import annotations

from starlette.datastructures import MutableHeaders
from starlette.types import ASGIApp, Message, Receive, Scope, Send

from app.config import Settings
from app.core.errors import PayloadTooLargeError

_MULTIPART_OVERHEAD = 4 * 1024 * 1024
"""Room beside the photographs for the form's own text fields and framing."""

_OTHER_BODY_BYTES = 16 * 1024 * 1024
"""The most a body that is not an upload form may be.

Smaller than a form's, because a JSON body is held in memory whole and then
again, several times larger, as what it parses to, while an upload goes to disk.
A full push of 2,000 sync records fits several times over.
"""


class BodyLimit:
    """Stops reading a request once it is bigger than anything the app sends.

    The endpoints check each photograph, but only after the whole request has
    been taken in. Without this, one request from anybody could fill the memory
    or the disk first.

    Counts as the body passes through and keeps nothing, so an endpoint that
    reads in pieces, and waits its turn before it does, still can.
    """

    def __init__(self, app: ASGIApp, *, form_bytes: int, other_bytes: int) -> None:
        self._app = app
        self._form_bytes = form_bytes
        self._other_bytes = other_bytes

    @staticmethod
    def sizes(settings: Settings) -> dict[str, int]:
        """The limits that leave room for whatever the settings allow."""
        photographs = settings.max_image_bytes * settings.max_images_per_request
        return {
            "form_bytes": photographs + _MULTIPART_OVERHEAD,
            "other_bytes": max(_OTHER_BODY_BYTES, 2 * settings.max_image_bytes),
        }

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self._app(scope, receive, send)
            return

        headers = dict(scope["headers"])
        is_form = headers.get(b"content-type", b"").lower().startswith(b"multipart/form-data")
        limit = self._form_bytes if is_form else self._other_bytes
        refusal = PayloadTooLargeError(
            f"The request is too large; the limit is {limit // (1024 * 1024)} MB."
        ).to_response()

        # Before a byte is read. The header is the caller's word, so the count
        # below is what holds when it is missing or untrue.
        declared = headers.get(b"content-length", b"")
        if declared.isdigit() and int(declared) > limit:
            await refusal(scope, receive, send)
            return

        taken = 0
        over = False
        started = False

        async def counted() -> Message:
            nonlocal taken, over
            message = await receive()
            taken += len(message.get("body", b""))
            if taken > limit:
                over = True
                raise _BodyTooLargeError
            return message

        async def guarded(message: Message) -> None:
            nonlocal started
            # The framework turns an error while reading a body into an answer
            # of its own, a 400 that says nothing useful. This one replaces it.
            if over and not started:
                raise _BodyTooLargeError
            started = True
            await send(message)

        try:
            await self._app(scope, counted, guarded)
        except _BodyTooLargeError:
            if started:
                raise
            await refusal(scope, receive, send)


class _BodyTooLargeError(Exception):
    """The body passed the limit. Never leaves this module unless mid-answer."""


_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
}


class SecurityHeaders:
    """Headers that tell a browser to treat an answer as data and nothing else."""

    def __init__(self, app: ASGIApp) -> None:
        self._app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        async def with_headers(message: Message) -> None:
            if message["type"] == "http.response.start":
                headers = MutableHeaders(scope=message)
                for name, value in _HEADERS.items():
                    headers.setdefault(name, value)
            await send(message)

        await self._app(scope, receive, with_headers)
