"""Reading a shop's page: what is sent out, what is believed, and how it fails."""

from __future__ import annotations

from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.api.v1.dependencies import get_shop_reader
from app.main import create_app
from app.services.selling.tavily import MAX_PAGE_CHARS, TavilySearch
from app.services.shopping.gemini_reader import GeminiShopReader
from app.services.shopping.reading import ShopReader
from tests.selling_support import KEY, Gemini, Recorder, reply, status

LINK = "https://shop.example/products/navy-merino-sweater"
PAGE = "Merino crew sweater. Navy. $1,048.50 was $1,200. 100% merino wool. Hand wash."
PRODUCT: dict[str, Any] = {
    "isGarment": True,
    "productName": "Merino crew sweater",
    "price": 1048.5,
    "currency": "USD",
    "type": "sweater",
    "typeConfidence": 0.95,
    "colors": [{"hex": "#1F2A44", "name": "Navy", "coverage": 1}],
    "colorConfidence": 0.6,
    "composition": [{"fiber": "wool", "percent": 100}],
    "compositionConfidence": 0.95,
}


def page(text: str) -> httpx.Response:
    return httpx.Response(
        200, json={"results": [{"url": LINK, "raw_content": text}], "failed_results": []}
    )


class Shop:
    """The endpoint, with both services it talks to faked at the transport."""

    def __init__(
        self,
        pages: httpx.Response | None = None,
        answer: httpx.Response | None = None,
        key: str | None = KEY,
    ) -> None:
        self.pages = Recorder(pages if pages is not None else page(PAGE))
        self.gemini = Gemini(answer if answer is not None else reply(PRODUCT))
        app = create_app()
        source = TavilySearch(
            key, client=httpx.AsyncClient(transport=httpx.MockTransport(self.pages))
        )
        reader = ShopReader(source, GeminiShopReader("test-key", client=self.gemini.client()))
        app.dependency_overrides[get_shop_reader] = lambda: reader
        self.client = TestClient(app)

    def read(self, url: str = LINK) -> dict[str, Any]:
        response = self.client.post("/v1/shop/read", json={"url": url})
        assert response.status_code == 200, response.text
        result: dict[str, Any] = response.json()["result"]
        return result


def test_a_product_page_becomes_a_garment() -> None:
    result = Shop().read()

    assert result["status"] == "ok"
    assert result["name"] == "Merino crew sweater"
    assert (result["price"], result["currency"]) == (1048.5, "USD")
    assert result["garment"]["type"]["value"] == "sweater"
    assert result["garment"]["colors"]["value"][0]["name"] == "Navy"


def test_the_page_is_asked_for_cheaply_with_the_key_in_the_header() -> None:
    shop = Shop()
    shop.read(f"{LINK}?color=navy&utm_source=mail&fbclid=abc#reviews")

    request = shop.pages.requests[0]
    assert str(request.url) == "https://api.tavily.com/extract"
    assert request.headers["authorization"] == f"Bearer {KEY}"
    assert shop.pages.bodies()[0] == {
        "urls": [f"{LINK}?color=navy"],
        "extract_depth": "basic",
        "format": "text",
    }


def test_a_long_page_is_cut_before_the_model_sees_it() -> None:
    shop = Shop(pages=page("x" * 50_000))
    shop.read()
    assert "x" * MAX_PAGE_CHARS in shop.gemini.prompts()[0]
    assert "x" * (MAX_PAGE_CHARS + 1) not in shop.gemini.prompts()[0]


@pytest.mark.parametrize("price", [999, 48.5, -1, True, "12"])
def test_a_price_that_is_not_on_the_page_is_dropped(price: object) -> None:
    result = Shop(answer=reply({**PRODUCT, "price": price})).read()
    assert result["status"] == "ok"
    assert "price" not in result
    assert "currency" not in result


def test_a_page_that_is_not_a_garment_is_unreadable() -> None:
    assert Shop(answer=reply({"isGarment": False})).read() == {"status": "unreadable"}


def test_a_page_that_refused_never_reaches_the_model() -> None:
    shop = Shop(pages=httpx.Response(200, json={"results": [], "failed_results": [{"url": LINK}]}))
    assert shop.read() == {"status": "unreadable"}
    assert shop.gemini.requests == []


@pytest.mark.parametrize(
    ("code", "expected"),
    [(432, "quotaExceeded"), (429, "quotaExceeded"), (401, "unavailable"), (500, "unavailable")],
)
def test_the_services_trouble_is_a_status(code: int, expected: str) -> None:
    assert Shop(pages=status(code)).read() == {"status": expected}


def test_a_malformed_reply_is_unavailable() -> None:
    assert Shop(pages=httpx.Response(200, json={"results": ["?"]})).read() == {
        "status": "unavailable"
    }


def test_the_models_trouble_is_a_status() -> None:
    assert Shop(answer=httpx.Response(500, json={})).read() == {"status": "unavailable"}
    assert Shop(answer=reply({**PRODUCT, "type": "spaceship"})).read() == {"status": "unavailable"}


def test_with_no_key_nothing_is_sent() -> None:
    shop = Shop(key=None)
    assert shop.read() == {"status": "notConfigured"}
    assert shop.pages.requests == []


@pytest.mark.parametrize(
    "url",
    [
        "",
        "ftp://shop.example/x",
        "javascript:alert(1)",
        "http://localhost/x",
        "http://127.0.0.1/x",
        "http://127.1/x",
        "http://[::1]/x",
        "http://169.254.169.254/latest/meta-data",
        "http://printer.local/x",
        "https://me:secret@shop.example/x",
        "https://shop.example:port/x",
        "https://shop.example/" + "x" * 3000,
    ],
)
def test_what_cannot_be_a_shop_is_refused(url: str) -> None:
    shop = Shop()
    assert shop.client.post("/v1/shop/read", json={"url": url}).status_code == 422
    assert shop.pages.requests == []


def test_the_wired_reader_works_without_any_key(client: TestClient) -> None:
    response = client.post("/v1/shop/read", json={"url": LINK})
    assert response.json()["result"] == {"status": "notConfigured"}
