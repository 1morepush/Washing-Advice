"""Sync endpoints.

Records have two operations, matching `SyncRemote` in the Dart core exactly: pull what has
changed, push what has changed locally. The server is a relay — it stores and
returns opaque records and does no reconciliation of its own.

That is the important architectural point. All the conflict rules — items merge
by provenance, events by union, counters by replay — live in `wardrobe_core`
and run **on the device**. Putting them here as well would mean two
implementations of the same subtle logic in two languages, and the one that
matters is the one that has to work offline anyway.

Handlers are `def` rather than `async def` on purpose: the store is synchronous
and FastAPI runs sync handlers in a threadpool. Declaring them `async` would
block the event loop on every write. The one exception is the photograph upload,
which has to count the bytes as they arrive and hands the rest to the threadpool
itself.

Photographs travel separately from records, by name, with the SHA-256 of their
bytes: list what is here, send what is missing, fetch what is absent. A client
too old to know about them simply never asks.
"""

from __future__ import annotations

import asyncio
import hashlib
from collections.abc import Iterator
from contextlib import contextmanager
from datetime import UTC, datetime

from fastapi import (
    APIRouter,
    Depends,
    Header,
    HTTPException,
    Path,
    Query,
    Request,
    Response,
    status,
)
from starlette.concurrency import run_in_threadpool

from app.api.v1.dependencies import get_sync_store
from app.config import Settings, get_settings
from app.core.errors import PayloadTooLargeError, UnsupportedMediaError
from app.core.request_limit import enforce_sync_limit
from app.schemas.sync import (
    SyncDeletedResponse,
    SyncImage,
    SyncImagesResponse,
    SyncPullResponse,
    SyncPushRequest,
    SyncPushResponse,
)
from app.services.sync.accounts import InvalidTokenError, account_for
from app.services.sync.pictures import NAME, SHA256, content_type_of
from app.services.sync.postgres import InvalidDatabaseUrlError
from app.services.sync.store import (
    ABSENT,
    AccountDeletedError,
    ImageConflictError,
    StorageFullError,
    StoredImage,
    StoreUnavailableError,
    SyncStore,
)

router = APIRouter(tags=["sync"])

UPLOAD_SECONDS = 90
"""How long one photograph may take to arrive. A connection that trickles would
otherwise hold its place for as long as it liked."""


def _account(
    request: Request,
    authorization: str | None = Header(default=None),
    settings: Settings = Depends(get_settings),
) -> str:
    """Resolves the bearer token to an account key, or refuses.

    Errors deliberately say what is wrong with the *request* and never echo the
    token, not even a prefix of it: this is a bearer credential, and error
    responses end up in logs, bug reports and screenshots.
    """
    if settings.sync_storage == "off":
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Sync is not enabled on this server.",
        )

    enforce_sync_limit(request)

    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="A sync token is required, as 'Authorization: Bearer <token>'.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        account = account_for(authorization[len("bearer ") :])
    except InvalidTokenError as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(error),
            headers={"WWW-Authenticate": "Bearer"},
        ) from error

    enforce_sync_limit(request, account=account)
    return account


def _store(account: str = Depends(_account)) -> SyncStore:
    """The store, for a request already known to be allowed one.

    Depends on the account so that a server with sync off never opens a database
    in the course of saying so.
    """
    try:
        return get_sync_store()
    except InvalidDatabaseUrlError as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(error)
        ) from error


@contextmanager
def _answering() -> Iterator[None]:
    """Turns what a store refuses into the status a client acts on."""
    try:
        yield
    except AccountDeletedError as error:
        raise HTTPException(status.HTTP_410_GONE, str(error)) from error
    except ImageConflictError as error:
        raise HTTPException(status.HTTP_412_PRECONDITION_FAILED, str(error)) from error
    except StorageFullError as error:
        raise HTTPException(status.HTTP_507_INSUFFICIENT_STORAGE, str(error)) from error
    except StoreUnavailableError as error:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, str(error)) from error


@router.get("/sync", response_model=None)
def pull(
    since: datetime | None = Query(
        default=None,
        description=(
            "Return everything changed at or after this instant. Omit on a "
            "fresh install to receive everything."
        ),
    ),
    account: str = Depends(_account),
    store: SyncStore = Depends(_store),
) -> dict[str, object]:
    with _answering():
        batch = store.pull(account, _as_utc(since))

    return SyncPullResponse(
        items=batch.items,
        events=batch.events,
        server_time=batch.server_time,
    ).to_wire()


@router.post("/sync", response_model=None)
def push(
    payload: SyncPushRequest,
    account: str = Depends(_account),
    settings: Settings = Depends(get_settings),
    store: SyncStore = Depends(_store),
) -> dict[str, object]:
    if payload.total > settings.max_sync_records_per_request:
        # A cap rather than silent truncation. Truncating would make the client
        # believe everything landed and advance its cursor past records the
        # server never stored — data loss that neither side could detect.
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail=(
                f"At most {settings.max_sync_records_per_request} records per "
                f"request; received {payload.total}. Sync in smaller batches."
            ),
        )

    with _answering():
        accepted_at = store.push(account, payload.items, payload.events)

    return SyncPushResponse(
        accepted_at=accepted_at,
        items=len(payload.items),
        events=len(payload.events),
    ).to_wire()


@router.delete("/sync", response_model=None)
def delete_everything(
    account: str = Depends(_account),
    store: SyncStore = Depends(_store),
) -> dict[str, object]:
    """Removes everything this account has here, and retires its token.

    Afterwards the account answers 410. Nothing on any device is touched.
    """
    with _answering():
        deleted = store.delete_account(account)
    return SyncDeletedResponse(
        items=deleted.items, events=deleted.events, images=deleted.images
    ).to_wire()


# --- Photographs --------------------------------------------------------------


def _image_name(name: str = Path()) -> str:
    if NAME.fullmatch(name) is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="That is not a name a photograph can have.",
        )
    return name


def _expected(if_match: str | None, if_none_match: str | None) -> str | None:
    """What the client believes is stored, from the standard headers."""
    if if_match is not None:
        return if_match.strip().strip('"')
    if if_none_match is not None and if_none_match.strip() == "*":
        return ABSENT
    return None


@router.get("/sync/images", response_model=None)
def list_images(
    account: str = Depends(_account),
    settings: Settings = Depends(get_settings),
    store: SyncStore = Depends(_store),
) -> dict[str, object]:
    with _answering():
        held = store.images(account)
    return SyncImagesResponse(
        images=[
            SyncImage(
                name=image.name,
                sha256=image.sha256,
                content_type=image.content_type,
                size=image.size,
            )
            for image in held
        ],
        max_image_bytes=settings.sync_max_image_bytes,
    ).to_wire()


@router.get("/sync/images/{name}")
def get_image(
    name: str = Depends(_image_name),
    account: str = Depends(_account),
    store: SyncStore = Depends(_store),
) -> Response:
    with _answering():
        found = store.image(account, name)
    if found is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "There is no photograph by that name.")
    image, data = found
    return Response(
        content=data,
        media_type=image.content_type,
        headers={
            "ETag": f'"{image.sha256}"',
            # One person's photograph: no proxy in between may keep a copy.
            "Cache-Control": "private, no-store",
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.put("/sync/images/{name}", response_model=None)
async def put_image(
    request: Request,
    name: str = Depends(_image_name),
    sha256: str = Header(alias="X-Content-SHA256"),
    if_match: str | None = Header(default=None),
    if_none_match: str | None = Header(default=None),
    account: str = Depends(_account),
    settings: Settings = Depends(get_settings),
    store: SyncStore = Depends(_store),
) -> dict[str, object]:
    """Keeps one photograph, sent as the raw body.

    The hash says what the client meant to send. A connection that dropped
    halfway, or anything that changed the bytes on the way, does not match it,
    and nothing is stored.
    """
    if SHA256.fullmatch(sha256) is None:
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_CONTENT, "X-Content-SHA256 must be 64 hex characters."
        )
    try:
        # A few at a time, and the wait is before the body is read: each upload
        # is held in memory whole, and this server has little to spare.
        async with request.app.state.sync_uploads, asyncio.timeout(UPLOAD_SECONDS):
            data = await _read_body(request, settings.sync_max_image_bytes)
            image = await run_in_threadpool(_checked, name, sha256, data)
            with _answering():
                await run_in_threadpool(
                    store.put_image,
                    account,
                    image,
                    data,
                    expected=_expected(if_match, if_none_match),
                )
    except TimeoutError as error:
        raise HTTPException(
            status.HTTP_408_REQUEST_TIMEOUT, "The photograph took too long to arrive."
        ) from error
    return SyncImage(
        name=image.name, sha256=image.sha256, content_type=image.content_type, size=image.size
    ).to_wire()


@router.delete("/sync/images/{name}", status_code=status.HTTP_204_NO_CONTENT)
def delete_image(
    name: str = Depends(_image_name),
    if_match: str | None = Header(default=None),
    account: str = Depends(_account),
    store: SyncStore = Depends(_store),
) -> None:
    with _answering():
        store.delete_image(account, name, expected=_expected(if_match, None))


async def _read_body(request: Request, limit: int) -> bytes:
    """The body, given up on as soon as it is over the limit.

    Counted as it arrives: the declared length is the client's word, and a
    chunked upload does not declare one.
    """
    too_large = PayloadTooLargeError(f"A synced photograph may be at most {limit // 1024} KB.")
    declared = request.headers.get("content-length", "")
    if declared.isdigit() and int(declared) > limit:
        raise too_large
    body = bytearray()
    async for chunk in request.stream():
        body += chunk
        if len(body) > limit:
            raise too_large
    return bytes(body)


def _checked(name: str, sha256: str, data: bytes) -> StoredImage:
    if hashlib.sha256(data).hexdigest() != sha256:
        raise HTTPException(
            status.HTTP_400_BAD_REQUEST, "The photograph did not arrive as it was sent."
        )
    content_type = content_type_of(data)
    if content_type is None:
        raise UnsupportedMediaError("Only JPEG, PNG and WebP photographs can be synced.")
    return StoredImage(name=name, sha256=sha256, content_type=content_type, size=len(data))


def _as_utc(moment: datetime | None) -> datetime | None:
    """Treats a naive timestamp as UTC.

    Clients are supposed to send an offset. One that does not is far more
    likely to mean UTC — the whole domain stores UTC — than to mean the
    server's local timezone, and comparing a naive value against a stored
    aware one raises rather than merely being wrong.
    """
    if moment is None:
        return None
    return moment if moment.tzinfo else moment.replace(tzinfo=UTC)
