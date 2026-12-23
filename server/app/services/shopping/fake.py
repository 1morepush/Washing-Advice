"""A page reader with no key and no network, for tests and local development."""

from __future__ import annotations

from app.schemas.common import Confident, Provenance
from app.schemas.scan import GarmentScanResult
from app.schemas.wardrobe import ItemType
from app.services.shopping.base import ShopProduct


class FakeShopReader:
    @property
    def name(self) -> str:
        return "fake"

    async def read(self, url: str, page: str) -> ShopProduct | None:
        if not page.strip():
            return None
        return ShopProduct(
            garment=GarmentScanResult(
                type=Confident[ItemType](
                    value=ItemType.SWEATER, confidence=0.9, source=Provenance.AI_INFERENCE
                )
            ),
            name="Example sweater",
        )
