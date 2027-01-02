"""The sync endpoints.

The store's behaviour is covered in `test_sync_store.py` against both
implementations. What is tested here is the HTTP layer: that the credential is
actually required, that one token cannot read another's wardrobe, and that the
round trip a device performs works end to end.
"""

from __future__ import annotations

import hashlib
import logging
import time
from collections.abc import Iterator
from typing import Any

import pytest
from fastapi.testclient import TestClient

from app.api.v1.dependencies import reset_wiring
from app.main import create_app
from tests.conftest import photo_bytes, png_bytes

# Long enough to satisfy the minimum, and obviously fake.
TOKEN_A = "a" * 40
TOKEN_B = "b" * 40


@pytest.fixture
def client(monkeypatch: pytest.MonkeyPatch) -> Iterator[TestClient]:
    # ':memory:' keeps the suite from writing a database file, and exercises
    # the branch a disposable deployment would use.
    monkeypatch.setenv("SYNC_DB_PATH", ":memory:")
    monkeypatch.setenv("SYNC_ENABLED", "true")
    reset_wiring()
    with TestClient(create_app()) as test_client:
        yield test_client
    reset_wiring()


def auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def push(
    client: TestClient,
    token: str,
    *,
    items: list[dict[str, Any]] | None = None,
    events: list[dict[str, Any]] | None = None,
):
    return client.post(
        "/v1/sync",
        json={"items": items or [], "events": events or []},
        headers=auth(token),
    )


class TestTheCredential:
    def test_pulling_without_a_token_is_refused(self, client: TestClient) -> None:
        response = client.get("/v1/sync")
        assert response.status_code == 401
        assert response.headers["www-authenticate"] == "Bearer"

    def test_pushing_without_a_token_is_refused(self, client: TestClient) -> None:
        assert client.post("/v1/sync", json={"items": [], "events": []}).status_code == 401

    def test_a_short_token_is_refused(self, client: TestClient) -> None:
        # The length is enforced rather than recommended: this token is the only
        # thing between a wardrobe and whoever guesses it.
        response = client.get("/v1/sync", headers=auth("short"))
        assert response.status_code == 401

    def test_a_non_bearer_scheme_is_refused(self, client: TestClient) -> None:
        response = client.get("/v1/sync", headers={"Authorization": f"Basic {TOKEN_A}"})
        assert response.status_code == 401

    def test_the_token_is_never_echoed_back(self, client: TestClient) -> None:
        # Error bodies end up in logs, bug reports and screenshots. A bearer
        # credential must not be in any of them, not even partially.
        response = client.get("/v1/sync", headers=auth("short"))
        assert "short" not in response.text

    def test_the_scheme_is_matched_case_insensitively(self, client: TestClient) -> None:
        # RFC 7235 says the scheme is case-insensitive, and some clients send
        # 'bearer'. Refusing those would be a bug that only shows up in the field.
        response = client.get("/v1/sync", headers={"Authorization": f"bearer {TOKEN_A}"})
        assert response.status_code == 200


class TestIsolation:
    def test_one_token_cannot_read_another_wardrobe(self, client: TestClient) -> None:
        push(client, TOKEN_A, items=[{"id": "mine"}])

        seen = client.get("/v1/sync", headers=auth(TOKEN_B)).json()
        assert seen["items"] == []


class TestTheRoundTrip:
    def test_pushing_then_pulling_returns_what_was_sent(self, client: TestClient) -> None:
        item = {"id": "tee", "name": "White tee", "composition": {"cotton": 100}}
        event = {"id": "e1", "type": "worn", "itemId": "tee"}

        pushed = push(client, TOKEN_A, items=[item], events=[event])
        assert pushed.status_code == 200
        assert pushed.json()["items"] == 1
        assert pushed.json()["events"] == 1

        pulled = client.get("/v1/sync", headers=auth(TOKEN_A)).json()
        assert pulled["items"] == [item]
        assert pulled["events"] == [event]

    def test_the_response_carries_the_cursor_to_store(self, client: TestClient) -> None:
        accepted_at = push(client, TOKEN_A, items=[{"id": "tee"}]).json()["acceptedAt"]

        # Exactly what a device does next: pull with the cursor it was given.
        pulled = client.get("/v1/sync", params={"since": accepted_at}, headers=auth(TOKEN_A))
        assert pulled.status_code == 200
        assert [i["id"] for i in pulled.json()["items"]] == ["tee"]

    def test_a_later_cursor_returns_nothing(self, client: TestClient) -> None:
        push(client, TOKEN_A, items=[{"id": "tee"}])
        time.sleep(0.03)  # Windows steps its clock about every 16 ms.
        server_time = client.get("/v1/sync", headers=auth(TOKEN_A)).json()["serverTime"]

        later = client.get("/v1/sync", params={"since": server_time}, headers=auth(TOKEN_A)).json()
        assert later["items"] == []

    def test_an_empty_push_is_accepted(self, client: TestClient) -> None:
        # The common case for a device with nothing new. It must not be an error.
        assert push(client, TOKEN_A).status_code == 200

    def test_pushing_the_same_item_twice_stores_one(self, client: TestClient) -> None:
        push(client, TOKEN_A, items=[{"id": "tee", "name": "old"}])
        push(client, TOKEN_A, items=[{"id": "tee", "name": "new"}])

        items = client.get("/v1/sync", headers=auth(TOKEN_A)).json()["items"]
        assert items == [{"id": "tee", "name": "new"}]


class TestLimits:
    def test_an_oversized_push_is_refused_rather_than_truncated(
        self, client: TestClient, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        # Truncating would let the client advance its cursor past records the
        # server never stored — data loss neither side could detect.
        monkeypatch.setenv("MAX_SYNC_RECORDS_PER_REQUEST", "3")
        reset_wiring()

        with TestClient(create_app()) as fresh:
            response = push(fresh, TOKEN_A, items=[{"id": f"i{n}"} for n in range(5)])

        assert response.status_code == 413


class TestWhenSyncIsOff:
    def test_the_endpoints_report_absence_rather_than_refusal(
        self, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        # 404 rather than 401: a deployment that does not offer sync should not
        # advertise that it has wardrobes behind a credential.
        monkeypatch.setenv("SYNC_ENABLED", "false")
        reset_wiring()

        with TestClient(create_app()) as off:
            assert off.get("/v1/sync", headers=auth(TOKEN_A)).status_code == 404

        reset_wiring()


def put(
    client: TestClient,
    token: str,
    name: str,
    data: bytes,
    *,
    sha256: str | None = None,
    **headers: str,
):
    return client.put(
        f"/v1/sync/images/{name}",
        content=data,
        headers={
            **auth(token),
            "X-Content-SHA256": sha256 or hashlib.sha256(data).hexdigest(),
            **{key.replace("_", "-"): value for key, value in headers.items()},
        },
    )


def listed(client: TestClient, token: str) -> list[dict[str, Any]]:
    response = client.get("/v1/sync/images", headers=auth(token))
    assert response.status_code == 200
    return response.json()["images"]


class TestPhotographs:
    def test_the_round_trip(self, client: TestClient) -> None:
        photo = photo_bytes(1)
        assert put(client, TOKEN_A, "tee-front-1", photo).status_code == 200

        digest = hashlib.sha256(photo).hexdigest()
        assert listed(client, TOKEN_A) == [
            {
                "name": "tee-front-1",
                "sha256": digest,
                "contentType": "image/png",
                "size": len(photo),
            }
        ]
        fetched = client.get("/v1/sync/images/tee-front-1", headers=auth(TOKEN_A))
        assert fetched.content == photo
        assert fetched.headers["content-type"] == "image/png"
        assert fetched.headers["x-content-type-options"] == "nosniff"
        assert "no-store" in fetched.headers["cache-control"]

    def test_every_operation_needs_the_token(self, client: TestClient) -> None:
        put(client, TOKEN_A, "tee", png_bytes())
        assert client.get("/v1/sync/images").status_code == 401
        assert client.get("/v1/sync/images/tee").status_code == 401
        assert client.put("/v1/sync/images/tee", content=b"").status_code in {401, 422}
        assert client.delete("/v1/sync/images/tee").status_code == 401
        assert client.delete("/v1/sync").status_code == 401

    def test_another_wardrobe_cannot_see_it(self, client: TestClient) -> None:
        put(client, TOKEN_A, "tee", png_bytes())
        assert listed(client, TOKEN_B) == []
        assert client.get("/v1/sync/images/tee", headers=auth(TOKEN_B)).status_code == 404
        client.delete("/v1/sync/images/tee", headers=auth(TOKEN_B))
        assert len(listed(client, TOKEN_A)) == 1

    def test_bytes_that_changed_on_the_way_are_refused(self, client: TestClient) -> None:
        cut_short = photo_bytes(1)[:-40]
        whole = hashlib.sha256(photo_bytes(1)).hexdigest()
        assert put(client, TOKEN_A, "tee", cut_short, sha256=whole).status_code == 400
        assert listed(client, TOKEN_A) == []

    @pytest.mark.parametrize(
        "data",
        [b"", b"<html>", b"\x89PNG\r\n\x1a\n and then nothing like one", b"GIF89a" + b"\0" * 40],
    )
    def test_only_pictures_are_kept(self, client: TestClient, data: bytes) -> None:
        # Judged by the bytes. Otherwise this is free storage for anything.
        response = put(client, TOKEN_A, "tee", data, Content_Type="image/png")
        assert response.status_code == 415
        assert listed(client, TOKEN_A) == []

    @pytest.mark.parametrize("name", ["..", ".hidden", "a%2Fb", "a%5Cb", "a b", "x" * 201])
    def test_a_name_that_could_mean_a_path_is_refused(self, client: TestClient, name: str) -> None:
        assert put(client, TOKEN_A, name, png_bytes()).status_code in {404, 405, 422}
        assert listed(client, TOKEN_A) == []

    def test_a_picture_is_replaced_only_by_who_saw_it(self, client: TestClient) -> None:
        first = hashlib.sha256(png_bytes(1)).hexdigest()
        put(client, TOKEN_A, "tee", png_bytes(1), If_None_Match="*")
        late = put(client, TOKEN_A, "tee", png_bytes(2), If_None_Match="*")
        assert late.status_code == 412
        assert put(client, TOKEN_A, "tee", png_bytes(2), If_Match=f'"{first}"').status_code == 200

    def test_deleting_one(self, client: TestClient) -> None:
        put(client, TOKEN_A, "tee", png_bytes())
        for _ in range(2):  # Repeating it is not an error.
            response = client.delete("/v1/sync/images/tee", headers=auth(TOKEN_A))
            assert response.status_code == 204
        assert listed(client, TOKEN_A) == []


class TestPhotographLimits:
    def test_one_that_is_too_large(
        self, client: TestClient, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        photo = photo_bytes(1)
        monkeypatch.setenv("SYNC_MAX_IMAGE_BYTES", str(len(photo) - 1))
        reset_wiring()
        assert put(client, TOKEN_A, "tee", photo).status_code == 413

        def chunks() -> Iterator[bytes]:
            yield photo[:100]
            yield photo[100:]

        # Without a declared length, which a client need not give.
        response = client.put(
            "/v1/sync/images/tee",
            content=chunks(),
            headers={**auth(TOKEN_A), "X-Content-SHA256": hashlib.sha256(photo).hexdigest()},
        )
        assert response.status_code == 413

    def test_a_full_wardrobe(self, client: TestClient, monkeypatch: pytest.MonkeyPatch) -> None:
        monkeypatch.setenv("SYNC_MAX_ACCOUNT_BYTES", "400")
        reset_wiring()
        assert put(client, TOKEN_A, "one", png_bytes(1)).status_code == 200
        assert put(client, TOKEN_A, "two", png_bytes(2)).status_code == 507

    def test_too_many_requests(self, monkeypatch: pytest.MonkeyPatch) -> None:
        monkeypatch.setenv("SYNC_DB_PATH", ":memory:")
        monkeypatch.setenv("SYNC_RATE_LIMIT_PER_MINUTE", "3")
        reset_wiring()
        with TestClient(create_app()) as limited:
            codes = [
                limited.get("/v1/sync/images", headers=auth(TOKEN_A)).status_code for _ in range(4)
            ]
            assert codes == [200, 200, 200, 429]
            refused = limited.get("/v1/sync/images", headers=auth(TOKEN_A))
            assert int(refused.headers["retry-after"]) > 0
            # One wardrobe from another address still has the one allowance.
            elsewhere = {**auth(TOKEN_A), "X-Forwarded-For": "203.0.113.9"}
            assert limited.get("/v1/sync/images", headers=elsewhere).status_code == 429

    def test_guessing_at_tokens_is_limited(self, monkeypatch: pytest.MonkeyPatch) -> None:
        monkeypatch.setenv("SYNC_DB_PATH", ":memory:")
        monkeypatch.setenv("SYNC_RATE_LIMIT_PER_MINUTE", "2")
        reset_wiring()
        with TestClient(create_app()) as limited:
            codes = [limited.get("/v1/sync", headers=auth("guess")).status_code for _ in range(3)]
        assert codes == [401, 401, 429]


class TestDeletingEverything:
    def test_it_all_goes_and_the_token_is_finished(self, client: TestClient) -> None:
        push(client, TOKEN_A, items=[{"id": "tee"}], events=[{"id": "e1"}])
        put(client, TOKEN_A, "tee", png_bytes())

        deleted = client.delete("/v1/sync", headers=auth(TOKEN_A))
        assert deleted.json() == {"items": 1, "events": 1, "images": 1}

        assert client.get("/v1/sync", headers=auth(TOKEN_A)).status_code == 410
        assert push(client, TOKEN_A, items=[{"id": "tee"}]).status_code == 410
        assert client.get("/v1/sync/images", headers=auth(TOKEN_A)).status_code == 410
        assert client.delete("/v1/sync", headers=auth(TOKEN_A)).status_code == 200


class TestAHostWithNoDisk:
    """`SYNC_REQUIRE_DATABASE`, which is how `render.yaml` ships."""

    def test_sync_stays_off_until_there_is_a_database(
        self, monkeypatch: pytest.MonkeyPatch, tmp_path: Any
    ) -> None:
        monkeypatch.setenv("SYNC_ENABLED", "true")
        monkeypatch.setenv("SYNC_REQUIRE_DATABASE", "true")
        monkeypatch.setenv("SYNC_DATABASE_URL", "  ")  # Left blank in the dashboard.
        monkeypatch.setenv("SYNC_DB_PATH", str(tmp_path / "sync.db"))
        reset_wiring()
        with TestClient(create_app()) as off:
            assert off.get("/v1/sync", headers=auth(TOKEN_A)).status_code == 404
            assert put(off, TOKEN_A, "tee", png_bytes()).status_code == 404
            assert off.delete("/v1/sync", headers=auth(TOKEN_A)).status_code == 404
        assert not (tmp_path / "sync.db").exists()

    def test_a_malformed_address_is_explained_without_repeating_it(
        self, monkeypatch: pytest.MonkeyPatch, caplog: pytest.LogCaptureFixture
    ) -> None:
        caplog.set_level(logging.DEBUG)
        monkeypatch.setenv("SYNC_DATABASE_URL", "hunter2")
        reset_wiring()
        with TestClient(create_app()) as broken:
            response = broken.get("/v1/sync", headers=auth(TOKEN_A))
            assert broken.get("/v1/health").status_code == 200
        assert response.status_code == 503
        assert "SYNC_DATABASE_URL" in response.json()["detail"]
        assert "hunter2" not in response.text + caplog.text
        assert TOKEN_A not in response.text + caplog.text
