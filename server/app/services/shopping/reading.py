"""Reading one shop page: its text from the search service, its meaning from a model."""

from __future__ import annotations

import logging

from app.schemas.selling import PriceSearchStatus
from app.schemas.shopping import ShopReading, ShopReadStatus
from app.services.ai.base import ProviderError
from app.services.selling.base import SearchError
from app.services.shopping.base import PageSource, ShopPageReader

logger = logging.getLogger(__name__)

_STATUSES = {
    PriceSearchStatus.NOT_CONFIGURED: ShopReadStatus.NOT_CONFIGURED,
    PriceSearchStatus.QUOTA_EXCEEDED: ShopReadStatus.QUOTA_EXCEEDED,
}


class ShopReader:
    def __init__(self, source: PageSource, reader: ShopPageReader) -> None:
        self._source = source
        self._reader = reader

    @property
    def stages(self) -> list[str]:
        return [self._source.name, self._reader.name]

    async def aclose(self) -> None:
        for part in (self._source, self._reader):
            closer = getattr(part, "aclose", None)
            if closer is not None:
                await closer()

    async def read(self, url: str) -> ShopReading:
        """Every way this can go wrong is a status, because the app goes on without it."""
        if not self._source.configured:
            return ShopReading(status=ShopReadStatus.NOT_CONFIGURED)
        try:
            page = await self._source.extract(url)
        except SearchError as error:
            return ShopReading(status=_STATUSES.get(error.status, ShopReadStatus.UNAVAILABLE))
        if not page.strip():
            return ShopReading(status=ShopReadStatus.UNREADABLE)

        try:
            product = await self._reader.read(url, page)
        except ProviderError as error:
            # The class only: a provider's message can quote the page.
            logger.warning("shop page not read: %s", type(error).__name__)
            return ShopReading(status=ShopReadStatus.UNAVAILABLE)
        if product is None:
            return ShopReading(status=ShopReadStatus.UNREADABLE)
        return ShopReading(
            status=ShopReadStatus.OK,
            garment=product.garment,
            name=product.name,
            price=product.price,
            currency=product.currency,
        )
