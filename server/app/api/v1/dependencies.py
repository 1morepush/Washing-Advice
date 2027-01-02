"""Wiring.

Assembles the pipeline from configuration: a knowledge-cache stage if enabled,
then the selected provider. Everything is built once per process and reused,
because the knowledge cache is only useful if it outlives a single request.
"""

from __future__ import annotations

from functools import lru_cache

from app.config import Settings, get_settings
from app.core.errors import ProviderUnavailableError
from app.services.ai import providers as _providers  # noqa: F401 — registers providers
from app.services.ai.base import ProviderError, StageCost, VisionProvider, VisionStage
from app.services.ai.knowledge_cache import (
    InMemoryKnowledgeCache,
    KnowledgeCache,
    KnowledgeCacheStage,
)
from app.services.ai.pipeline import VisionPipeline
from app.services.ai.registry import registry
from app.services.ai.stages import ProviderStage
from app.services.chat.base import ChatAdviser
from app.services.chat.fake import FakeChatAdviser
from app.services.chat.gemini_adviser import GeminiChatAdviser
from app.services.condition.base import ConditionReader
from app.services.condition.fake import FakeConditionReader
from app.services.condition.gemini_reader import GeminiConditionReader
from app.services.images.chain import FallbackRemover
from app.services.images.cutout import BackgroundRemover, BorderSampledRemover
from app.services.images.learned import LearnedRemover
from app.services.machines.base import MachineIdentifier
from app.services.machines.fake import FakeMachineIdentifier
from app.services.machines.gemini_identifier import GeminiMachineIdentifier
from app.services.selling.base import ComparableReader, ListingDescriber
from app.services.selling.cache import PriceCache
from app.services.selling.fake import FakeListingDescriber
from app.services.selling.gemini_describer import GeminiListingDescriber
from app.services.selling.gemini_reader import GeminiComparableReader
from app.services.selling.prices import PriceSearcher
from app.services.selling.regex_reader import RegexComparableReader
from app.services.selling.tavily import TavilySearch
from app.services.shopping.base import ShopPageReader
from app.services.shopping.fake import FakeShopReader
from app.services.shopping.gemini_reader import GeminiShopReader
from app.services.shopping.reading import ShopReader
from app.services.stains.base import StainAdviser
from app.services.stains.fake import FakeStainAdviser
from app.services.stains.gemini_adviser import GeminiStainAdviser
from app.services.style.base import Stylist
from app.services.style.fake import FakeStylist
from app.services.style.gemini_stylist import GeminiStylist
from app.services.sync.postgres import PostgresSyncStore
from app.services.sync.store import (
    InMemorySyncStore,
    SqliteSyncStore,
    StorageLimits,
    SyncStore,
)
from app.services.worn.base import WornScanner
from app.services.worn.fake import FakeWornScanner
from app.services.worn.gemini_scanner import GeminiWornScanner


@lru_cache
def get_background_remover() -> BackgroundRemover:
    """The background remover described by `CUTOUT_REMOVER`.

    Cached because the learned remover owns the model session and the lock that
    keeps it to one inference at a time: a per-request instance would have
    neither. Behind the interface, so no caller knows which one it got.
    """
    classical = BorderSampledRemover()
    if get_settings().cutout_remover == "classical":
        return classical
    return FallbackRemover(LearnedRemover(), classical)


@lru_cache
def get_sync_store() -> SyncStore:
    """The sync store, built once per process.

    Cached because SQLite connections are not free and because the in-memory
    variant would otherwise lose everything between requests — which would look
    exactly like a server that silently drops data.
    """
    settings = get_settings()
    limits = StorageLimits(
        account_bytes=settings.sync_max_account_bytes,
        total_bytes=settings.sync_max_total_bytes,
        account_images=settings.sync_max_account_images,
    )
    if settings.sync_database_url:
        return PostgresSyncStore(settings.sync_database_url, limits)
    if settings.sync_db_path == ":memory:":
        return InMemorySyncStore(limits)
    return SqliteSyncStore(settings.sync_db_path, limits)


@lru_cache
def get_knowledge_cache() -> KnowledgeCache:
    """The process-wide cache.

    Cached deliberately: a per-request cache would never hit, which would make
    the whole memory stage decorative.
    """
    settings = get_settings()
    return InMemoryKnowledgeCache(max_entries=settings.knowledge_cache_max_entries)


@lru_cache
def get_pipeline() -> VisionPipeline:
    """Builds the pipeline described by the current settings."""
    settings: Settings = get_settings()
    cache = get_knowledge_cache() if settings.knowledge_cache_enabled else None

    stages: list[VisionStage] = []
    if cache is not None:
        stages.append(KnowledgeCacheStage(cache))

    try:
        provider = registry.create(settings.vision_provider)
    except KeyError as error:
        raise ProviderUnavailableError(
            str(error),
            hint=f"registered providers: {', '.join(registry.names)}",
        ) from error
    except ProviderError as error:
        raise ProviderUnavailableError(
            str(error),
            hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
        ) from error

    _live_providers.append(provider)
    stages.append(ProviderStage(provider, cost=StageCost.NETWORK, cache=cache))

    return VisionPipeline(
        stages,
        sufficient_confidence=settings.sufficient_confidence,
    )


_live_providers: list[VisionProvider] = []
"""Providers built by `get_pipeline`, so their connection pools can be closed.

Tracked here rather than reached for through the pipeline's stages, which would
mean the shutdown path depended on the pipeline's internal shape.
"""

_live_identifiers: list[MachineIdentifier] = []
"""The same idea as `_live_providers`, for machine identifiers.

Kept separate rather than sharing that list: `MachineIdentifier` does not
structurally satisfy `VisionProvider` (different methods entirely), so typing
`_live_providers` to accept both would widen it for a shutdown-bookkeeping
convenience that only this module needs.
"""

_live_advisers: list[StainAdviser] = []
"""The same again for stain advisers, and separate for the same reason."""

_live_stylists: list[Stylist] = []
"""And again for stylists."""

_live_readers: list[ConditionReader] = []
"""And again for condition readers."""

_live_chat_advisers: list[ChatAdviser] = []
"""And again for chat advisers."""

_live_describers: list[ListingDescriber] = []
"""And again for listing describers."""

_live_searchers: list[PriceSearcher] = []
"""And again for price searchers, which hold the search's connection pool."""

_live_shop_readers: list[ShopReader] = []
"""The same idea again, for the shop page reader."""

_live_worn_scanners: list[WornScanner] = []
"""And again for worn-photo scanners."""


@lru_cache
def get_worn_scanner() -> WornScanner:
    """The worn-photo scanner described by the current settings.

    Reuses `VISION_PROVIDER` like every other AI-backed dependency here: there
    is one AI backend either way, and `/health` already says accurately whether
    it will work.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        scanner: WornScanner = FakeWornScanner()
    else:
        try:
            scanner = GeminiWornScanner.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_worn_scanners.append(scanner)
    return scanner


@lru_cache
def get_stain_adviser() -> StainAdviser:
    """The stain adviser described by the current settings.

    Follows `get_machine_identifier` exactly, including reusing
    `VISION_PROVIDER` rather than adding a second setting: there is one AI
    backend either way, and a separate switch would only ever move in lockstep
    with this one.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        adviser: StainAdviser = FakeStainAdviser()
    else:
        try:
            adviser = GeminiStainAdviser.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_advisers.append(adviser)
    return adviser


@lru_cache
def get_stylist() -> Stylist:
    """The stylist described by the current settings.

    Reuses `VISION_PROVIDER` for the same reason the adviser and the
    identifier do: there is one AI backend either way, and a second setting
    would only ever move in lockstep with this one.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        stylist: Stylist = FakeStylist()
    else:
        try:
            stylist = GeminiStylist.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_stylists.append(stylist)
    return stylist


@lru_cache
def get_chat_adviser() -> ChatAdviser:
    """The chat adviser described by the current settings.

    Reuses `VISION_PROVIDER` like every other AI-backed dependency here, even
    though this one never sees an image: there is one AI backend either way,
    and a second setting would only ever move in lockstep with this one.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        adviser: ChatAdviser = FakeChatAdviser()
    else:
        try:
            adviser = GeminiChatAdviser.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_chat_advisers.append(adviser)
    return adviser


@lru_cache
def get_condition_reader() -> ConditionReader:
    """The condition reader described by the current settings.

    Reuses `VISION_PROVIDER` like every other AI-backed dependency here.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        reader: ConditionReader = FakeConditionReader()
    else:
        try:
            reader = GeminiConditionReader.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_readers.append(reader)
    return reader


@lru_cache
def get_listing_describer() -> ListingDescriber:
    """The listing describer described by the current settings.

    Reuses `VISION_PROVIDER` like every other AI-backed dependency here: there is
    one AI backend either way.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        describer: ListingDescriber = FakeListingDescriber()
    else:
        try:
            describer = GeminiListingDescriber.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_describers.append(describer)
    return describer


@lru_cache
def get_price_searcher() -> PriceSearcher:
    """The price searcher described by the current settings.

    Built once and kept, because its cache is only worth anything if it outlives
    a request: a per-request cache would never hit, and reopening a listing
    would spend two more of the month's free searches every time.

    The search is Tavily whether or not there is a key; without one it reports
    "not configured" and makes no call, so the endpoint answers rather than
    failing to start. The reader follows `VISION_PROVIDER` like every other
    AI-backed dependency: a model when Gemini is selected, a pattern when it is
    not.
    """
    settings = get_settings()

    reader: ComparableReader
    if settings.vision_provider == "fake":
        reader = RegexComparableReader()
    else:
        try:
            reader = GeminiComparableReader.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    searcher = PriceSearcher(
        TavilySearch.from_settings(settings),
        reader,
        PriceCache(
            ttl_seconds=settings.price_search_cache_seconds,
            max_entries=settings.price_search_cache_entries,
        ),
    )
    _live_searchers.append(searcher)
    return searcher


@lru_cache
def get_shop_reader() -> ShopReader:
    """The shop page reader described by the current settings.

    Pages come through the same search key as prices, and are read by the same
    model as everything else, so there is no setting of its own to get wrong.
    """
    settings = get_settings()
    page_reader: ShopPageReader
    if settings.vision_provider == "fake":
        page_reader = FakeShopReader()
    else:
        try:
            page_reader = GeminiShopReader.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    reader = ShopReader(TavilySearch.from_settings(settings), page_reader)
    _live_shop_readers.append(reader)
    return reader


@lru_cache
def get_machine_identifier() -> MachineIdentifier:
    """The machine identifier described by the current settings.

    Reuses `VISION_PROVIDER` rather than adding a second setting: there is one
    AI backend either way, and `/health`'s existing `geminiConfigured` /
    `visionProvider` fields already describe accurately whether this will
    work — a separate setting would only ever move in lockstep with this one.
    """
    settings = get_settings()
    if settings.vision_provider == "fake":
        identifier: MachineIdentifier = FakeMachineIdentifier()
    else:
        try:
            identifier = GeminiMachineIdentifier.from_settings(settings)
        except ProviderError as error:
            raise ProviderUnavailableError(
                str(error),
                hint="set GEMINI_API_KEY, or set VISION_PROVIDER=fake",
            ) from error

    _live_identifiers.append(identifier)
    return identifier


async def close_providers() -> None:
    """Releases every live provider's and identifier's resources, at shutdown."""
    for provider in (
        *_live_providers,
        *_live_identifiers,
        *_live_advisers,
        *_live_stylists,
        *_live_readers,
        *_live_chat_advisers,
        *_live_describers,
        *_live_searchers,
        *_live_shop_readers,
        *_live_worn_scanners,
    ):
        closer = getattr(provider, "aclose", None)
        if closer is not None:
            await closer()
    _live_providers.clear()
    _live_identifiers.clear()
    _live_advisers.clear()
    _live_stylists.clear()
    _live_readers.clear()
    _live_chat_advisers.clear()
    _live_describers.clear()
    _live_searchers.clear()
    _live_shop_readers.clear()
    _live_worn_scanners.clear()


def reset_wiring() -> None:
    """Clears the cached singletons.

    For tests, which build the app repeatedly with different settings in one
    process and would otherwise get the first pipeline every time.
    """
    get_pipeline.cache_clear()
    get_machine_identifier.cache_clear()
    get_stain_adviser.cache_clear()
    get_stylist.cache_clear()
    get_condition_reader.cache_clear()
    get_chat_adviser.cache_clear()
    get_listing_describer.cache_clear()
    get_price_searcher.cache_clear()
    get_shop_reader.cache_clear()
    get_worn_scanner.cache_clear()
    get_knowledge_cache.cache_clear()
    get_background_remover.cache_clear()
    # Closed before it is dropped: a SQLite store left to the garbage collector
    # holds its file handle and its WAL, and the next test opening the same
    # path inherits both.
    if get_sync_store.cache_info().currsize:
        get_sync_store().close()
    get_sync_store.cache_clear()
    _live_providers.clear()
    _live_identifiers.clear()
    _live_advisers.clear()
    _live_stylists.clear()
    _live_readers.clear()
    _live_chat_advisers.clear()
    _live_describers.clear()
    _live_searchers.clear()
    _live_shop_readers.clear()
    _live_worn_scanners.clear()
    get_settings.cache_clear()
