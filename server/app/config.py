"""Application settings.

Everything the service needs to run, resolved once from the environment. The
Gemini key is deliberately optional: the whole service must be runnable, and its
full test suite passable, with no credentials at all — otherwise nobody can work
on it without a billing account, and CI cannot run.
"""

from __future__ import annotations

from functools import lru_cache
from typing import Literal

from pydantic import Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "washing-advice-server"
    debug: bool = False

    # --- Vision -------------------------------------------------------------

    vision_provider: str = Field(
        default="fake",
        description=(
            "Which registered provider to use. Defaults to 'fake' so the "
            "service starts and every test runs without credentials."
        ),
    )

    gemini_api_key: str | None = Field(
        default=None,
        # Out of `repr()` for the reason given on the search key below.
        repr=False,
        description="Set to enable the Gemini provider. Never logged.",
    )
    # gemini-2.5-flash was the default until Google stopped issuing it to new
    # API keys — a deprecation on Google's side, not a name this app got
    # wrong; ai.google.dev/gemini-api/docs/latest-model names the current
    # generally-available replacement.
    gemini_model: str = "gemini-3.6-flash"
    gemini_base_url: str = "https://generativelanguage.googleapis.com/v1beta"
    gemini_timeout_seconds: float = 45.0

    @field_validator(
        "gemini_api_key",
        "vision_provider",
        "gemini_model",
        "gemini_base_url",
        "tavily_base_url",
        mode="before",
    )
    @classmethod
    def _trim(cls, value: object) -> object:
        """Strips surrounding whitespace from values typed into a dashboard.

        These arrive from a web form, where a trailing space is invisible and
        survives a copy-paste. Untrimmed, `VISION_PROVIDER=" gemini"` misses an
        exact dict lookup and reports "unknown vision provider", and a space in
        the model name becomes `%20` in a URL and returns a 404 — both of which
        read as "the service is broken" rather than "there is a stray space".
        """
        return value.strip() if isinstance(value, str) else value

    @field_validator("gemini_model", mode="after")
    @classmethod
    def _bare_model_name(cls, value: str) -> str:
        """Accepts a model name with or without the `models/` prefix.

        Google's documentation and its own ListModels response both name models
        as `models/gemini-2.5-flash`, so that is the form anyone copying from
        either will paste. The request path already supplies `models/`, so the
        prefix would be doubled and the API answers 404 — naming a model that
        looks right in the dashboard and is wrong only in the URL.
        """
        return value.removeprefix("models/").strip("/")

    # --- Pipeline -----------------------------------------------------------

    sufficient_confidence: float = Field(
        default=0.85,
        ge=0.0,
        le=1.0,
        description=(
            "Confidence at which the pipeline stops and skips remaining, more expensive stages."
        ),
    )

    knowledge_cache_enabled: bool = True
    knowledge_cache_max_entries: int = 2_048

    # --- Sync ---------------------------------------------------------------

    sync_enabled: bool = Field(
        default=True,
        description=(
            "Serve the sync endpoints. Off makes them 404 rather than 401, so "
            "a deployment that does not offer sync does not advertise it."
        ),
    )

    sync_db_path: str = Field(
        default="data/sync.db",
        description="Where synced records are kept. ':memory:' for a disposable server.",
    )

    sync_database_url: str | None = Field(
        default=None,
        # A credential, so out of `repr()` for the reason given on the search key.
        repr=False,
        description=(
            "A Postgres connection string. Set, synced wardrobes are kept there "
            "instead of in `sync_db_path`. Never logged."
        ),
    )

    sync_require_database: bool = Field(
        default=False,
        description=(
            "Offer sync only when `sync_database_url` is set. For a host that "
            "loses its disk when it sleeps: a device that has pushed sends only "
            "what changes afterwards, so a server that forgets is silent loss."
        ),
    )

    sync_max_image_bytes: int = Field(
        default=8 * 1024 * 1024,
        ge=1,
        description="The largest single photograph or cutout sync will keep.",
    )
    sync_max_account_bytes: int = Field(
        default=400 * 1024 * 1024,
        ge=0,
        description="Records and photographs one wardrobe may keep, together. 0 = no limit.",
    )
    sync_max_total_bytes: int = Field(
        default=800 * 1024 * 1024,
        ge=0,
        description=(
            "The same across every wardrobe. Anyone can make up a token, so this "
            "is what protects the database. The default fits inside the 1 GB of a "
            "free Neon project. 0 = no limit."
        ),
    )
    sync_max_account_images: int = Field(
        default=5_000,
        ge=0,
        description="Photographs and cutouts one wardrobe may keep. 0 = no limit.",
    )
    sync_rate_limit_per_minute: int = Field(
        default=240,
        ge=0,
        description=(
            "Sync requests per minute from one address, and separately for one "
            "wardrobe. Each photograph is a request. 0 = no limit."
        ),
    )
    sync_rate_limit_per_day: int = Field(
        default=5_000,
        ge=0,
        description="The same per rolling day. 0 = no limit.",
    )

    max_sync_records_per_request: int = Field(
        default=2_000,
        description=(
            "Cap on one push. Exceeding it is refused rather than truncated: a "
            "truncated push would advance the client's cursor past records the "
            "server never stored."
        ),
    )

    # --- Selling ------------------------------------------------------------

    tavily_api_key: str | None = Field(
        default=None,
        # Out of `repr()` as well as `describe()`: a settings object that ends
        # up in a log line, a traceback or a debugger pane would otherwise print
        # the key it was built to keep out of them.
        repr=False,
        description=(
            "Set to enable live prices in the Sell tab; free at tavily.com. "
            "Without it the price search answers 'notConfigured'. Never logged."
        ),
    )
    tavily_base_url: str = "https://api.tavily.com"
    tavily_timeout_seconds: float = Field(
        default=20.0,
        gt=0,
        description=(
            "Per search. Two run at once, so this is also the longest the "
            "search half of a price lookup can take."
        ),
    )

    price_search_cache_seconds: int = Field(
        default=6 * 60 * 60,
        ge=0,
        description=(
            "How long an answered price search is remembered. Every search "
            "spends free-allowance credits, and a listing is reopened far more "
            "often than the market for a grey sweatshirt moves. 0 turns it off."
        ),
    )
    price_search_cache_entries: int = Field(
        default=200,
        ge=0,
        description="How many answered searches are kept; the least recently used go first.",
    )

    @field_validator("tavily_api_key", "sync_database_url", mode="before")
    @classmethod
    def _trim_search_key(cls, value: object) -> object:
        """Trims the key, and reads a blank one as no key.

        A secret pasted into a dashboard picks up a newline or a trailing space
        as readily as anything else, and an untrimmed one goes into an
        `Authorization` header as a key the service has never issued: every
        search then reads as "the search key was rejected" while the dashboard
        looks right. A field left empty arrives as `""`, which would otherwise
        count as configured and make a call that can only fail.
        """
        if isinstance(value, str):
            return value.strip() or None
        return value

    # --- Request rate limits ------------------------------------------------
    # In-process, so per instance and forgotten on restart. 0 turns a limit off.

    rate_limit_per_minute: int = Field(
        default=20,
        ge=0,
        description="AI requests one client address may make per minute. 0 = no limit.",
    )
    rate_limit_per_day: int = Field(
        default=200,
        ge=0,
        description="AI requests one client address may make per rolling day. 0 = no limit.",
    )
    rate_limit_global_per_day: int = Field(
        default=1_000,
        ge=0,
        description=(
            "AI requests the whole server will accept per rolling day, from "
            "everyone: the cap that protects the free Gemini and Tavily allowances. "
            "0 = no limit."
        ),
    )
    rate_limit_max_clients: int = Field(
        default=2_000,
        ge=1,
        description="Addresses tracked at once; the least recently seen is evicted.",
    )
    rate_limit_trust_forwarded_for: bool = Field(
        default=False,
        description=(
            "Identify clients by Cloudflare's CF-Connecting-IP header. Only for a "
            "server every request reaches through Cloudflare, as on Render: "
            "anywhere else the header is whatever the caller writes. Off, the "
            "address is the one the web server reports."
        ),
    )

    # --- Cutouts --------------------------------------------------------------

    cutout_remover: Literal["learned", "classical"] = Field(
        default="learned",
        description=(
            "Which background remover makes garment cutouts. 'learned' runs the "
            "bundled u2netp model and falls back to 'classical' (a border-colour "
            "rule) when it cannot run; 'classical' never loads the model."
        ),
    )
    cutout_rate_limit_per_minute: int = Field(
        default=12,
        ge=0,
        description=(
            "Cutouts one client address may request per minute. Their own limit, "
            "separate from the AI endpoints': a cutout spends CPU and memory, not "
            "the Gemini allowance. 0 = no limit."
        ),
    )
    cutout_rate_limit_per_day: int = Field(
        default=600,
        ge=0,
        description="Cutouts one client address may request per rolling day. 0 = no limit.",
    )
    cutout_max_waiting: int = Field(
        default=3,
        ge=1,
        description=(
            "Cutouts that may be in flight at once, one running and the rest queued "
            "behind it. More are told to retry shortly: every queued request holds "
            "its upload in memory."
        ),
    )

    # --- Request limits -----------------------------------------------------

    max_image_bytes: int = Field(
        default=8 * 1024 * 1024,
        description="Per-image cap. Phone cameras produce 3-6 MB JPEGs.",
    )
    max_images_per_request: int = 6

    # --- CORS -----------------------------------------------------------

    cors_allowed_origins: str = Field(
        default="https://1morepush.github.io",
        description=(
            "Comma-separated browser origins allowed to call this API. "
            "Local development origins (http://localhost:*) are always allowed "
            "in addition to this list."
        ),
    )

    @property
    def cors_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_allowed_origins.split(",") if origin.strip()]

    @property
    def sync_storage(self) -> Literal["off", "postgres", "sqlite", "memory"]:
        """Where synced wardrobes go, or "off" when sync is not offered."""
        if not self.sync_enabled:
            return "off"
        if self.sync_database_url:
            return "postgres"
        if self.sync_require_database:
            return "off"
        return "memory" if self.sync_db_path == ":memory:" else "sqlite"

    @property
    def gemini_configured(self) -> bool:
        return bool(self.gemini_api_key)

    @property
    def tavily_configured(self) -> bool:
        return bool(self.tavily_api_key)

    def describe(self) -> dict[str, object]:
        """A safe-to-log summary.

        Reports whether a credential is present, never its value — this is the
        function that gets called on startup and in the health endpoint.
        """
        return {
            "app_name": self.app_name,
            "vision_provider": self.vision_provider,
            "gemini_configured": self.gemini_configured,
            "gemini_model": self.gemini_model if self.gemini_configured else None,
            "tavily_configured": self.tavily_configured,
            "sync_storage": self.sync_storage,
            "knowledge_cache_enabled": self.knowledge_cache_enabled,
            "sufficient_confidence": self.sufficient_confidence,
        }


@lru_cache
def get_settings() -> Settings:
    """Cached settings, so the environment is read once per process."""
    return Settings()
