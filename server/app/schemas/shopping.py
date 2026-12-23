"""Reading a shop's page into a garment: the contract for `POST /v1/shop/read`."""

from __future__ import annotations

import ipaddress
from enum import StrEnum
from typing import Annotated
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit

from pydantic import ConfigDict, Field, StringConstraints, field_validator

from app.schemas.base import WireModel
from app.schemas.scan import GarmentScanResult, ScanDiagnostics

MAX_LINK_CHARS = 2_000

# What an advert or a share button added. They say who clicked and never what is
# for sale, so they are not passed on.
_TRACKERS = frozenset({"gclid", "fbclid", "msclkid", "dclid", "igshid", "mc_cid", "mc_eid"})


class ShopReadStatus(StrEnum):
    """How the reading went. Never an HTTP error: the app can go on from the link alone."""

    OK = "ok"
    NOT_CONFIGURED = "notConfigured"
    QUOTA_EXCEEDED = "quotaExceeded"
    UNAVAILABLE = "unavailable"

    UNREADABLE = "unreadable"
    """The page was refused, was empty, or is not one garment for sale."""


class ShopReadRequest(WireModel):
    model_config = ConfigDict(extra="forbid")

    url: Annotated[str, StringConstraints(strip_whitespace=True, max_length=MAX_LINK_CHARS)]

    @field_validator("url", mode="after")
    @classmethod
    def _a_public_page(cls, value: str) -> str:
        """Refuses what cannot be a shop, and tidies what can.

        This server never fetches the address itself: the search service does,
        from its own network. The check is still here so that an address on
        somebody's own network, or one with a password in it, is not sent out.
        """
        parts = urlsplit(value)
        try:
            host, _ = parts.hostname, parts.port
        except ValueError as error:
            raise ValueError("is not a web address") from error
        if parts.scheme not in {"http", "https"} or not host or "." not in host:
            raise ValueError("must be a web address starting with http:// or https://")
        if parts.username or parts.password:
            raise ValueError("must not carry a user name or password")
        if host.endswith((".local", ".internal", ".localhost")) or _is_address(host):
            raise ValueError("must be a public web address")

        query = [
            (key, given)
            for key, given in parse_qsl(parts.query)
            if key.lower() not in _TRACKERS and not key.lower().startswith("utm_")
        ]
        return urlunsplit((parts.scheme, parts.netloc, parts.path, urlencode(query), ""))


def _is_address(host: str) -> bool:
    try:
        ipaddress.ip_address(host)
    except ValueError:
        # "127.1" and "0177.0.0.1" are addresses to some clients and to no
        # parser, and no shop's name ends in a number.
        return host.rsplit(".", 1)[-1].isdigit()
    return True


class ShopReading(WireModel):
    status: ShopReadStatus
    garment: GarmentScanResult | None = None
    name: str | None = Field(default=None, description="The product's name, as the shop has it.")
    price: float | None = Field(default=None, gt=0, description="Only when it is on the page.")
    currency: str | None = None


class ShopReadResponse(WireModel):
    result: ShopReading
    diagnostics: ScanDiagnostics
