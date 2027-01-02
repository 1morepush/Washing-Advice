"""The application.

    uv run uvicorn app.main:app --reload

Starts with an empty environment: the default provider is the deterministic
fake, so the service is runnable and its whole test suite passes without
credentials. A service that cannot start without a billing account is a service
nobody can contribute to.
"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1.dependencies import close_providers
from app.api.v1.router import api_router
from app.config import get_settings
from app.core.errors import install_error_handlers
from app.core.http_guard import BodyLimit, SecurityHeaders
from app.core.request_limit import (
    cutout_limiter_from_settings,
    limiter_from_settings,
    sync_limiter_from_settings,
)

logger = logging.getLogger(__name__)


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
    )

    # Inside the CORS middleware below, which is added after it, so that a page
    # can read the refusal instead of being told only that the request failed.
    app.add_middleware(BodyLimit, **BodyLimit.sizes(get_settings()))

    # The app is a browser page (a GitHub Pages PWA) calling this API from a
    # different origin, so without this every request is blocked by the
    # browser before it ever reaches a route.
    app.add_middleware(
        CORSMiddleware,
        allow_origins=get_settings().cors_origins,
        allow_origin_regex=r"http://localhost(:\d+)?",
        allow_methods=["*"],
        allow_headers=["*"],
        # A browser hides every header it was not told about from the page, and
        # without this one the app cannot tell a minute's wait from a day's.
        expose_headers=["Retry-After"],
        # For a server at home. Some browsers ask, before letting a public page
        # talk to a private address, whether that address expects it. Which
        # pages may is still decided by the origins above.
        allow_private_network=True,
    )

    app.add_middleware(SecurityHeaders)

    install_error_handlers(app)
    app.state.request_limiter = limiter_from_settings()
    app.state.cutout_limiter = cutout_limiter_from_settings()
    app.state.sync_limiter = sync_limiter_from_settings()
    app.state.sync_uploads = asyncio.Semaphore(3)
    app.include_router(api_router)

    return app


app = create_app()
