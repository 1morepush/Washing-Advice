"""The two halves of reading a shop's page: getting its text, and understanding it."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol, runtime_checkable

from app.schemas.scan import GarmentScanResult


@dataclass(frozen=True, slots=True)
class ShopProduct:
    """One garment for sale, as its page describes it."""

    garment: GarmentScanResult
    name: str | None = None
    price: float | None = None
    currency: str | None = None


@runtime_checkable
class ShopPageReader(Protocol):
    @property
    def name(self) -> str: ...

    async def read(self, url: str, page: str) -> ShopProduct | None:
        """What [page] sells, or None when it is not one garment for sale."""
        ...


@runtime_checkable
class PageSource(Protocol):
    """Where a page's text comes from. Raises `SearchError` when it cannot be had."""

    @property
    def name(self) -> str: ...

    @property
    def configured(self) -> bool: ...

    async def extract(self, url: str) -> str: ...
