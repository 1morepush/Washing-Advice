"""The sync store contract.

Every implementation runs the same tests. The in-memory one is the readable
definition of what the operations mean; the SQLite and Postgres ones are what
actually ship, and a divergence between them is a failing test rather than
something a user discovers as missing data.

Postgres needs a server to talk to, so it joins in when `SYNC_TEST_DATABASE_URL`
names one and is skipped otherwise. CI runs it in a job of its own. **Point it at
a database kept for this**: each test empties the sync tables.
"""

from __future__ import annotations

import hashlib
import os
import threading
import time
from collections.abc import Callable, Iterator
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import psycopg
import pytest

from app.services.sync.postgres import (
    InvalidDatabaseUrlError,
    PostgresSyncStore,
    connection_info,
)
from app.services.sync.store import (
    ABSENT,
    AccountDeletedError,
    Deleted,
    ImageConflictError,
    InMemorySyncStore,
    SqliteSyncStore,
    StorageFullError,
    StorageLimits,
    StoredImage,
    StoreUnavailableError,
    SyncStore,
)

ACCOUNT = "account-a"
OTHER = "account-b"


DATABASE_URL = os.environ.get("SYNC_TEST_DATABASE_URL", "")
needs_postgres = pytest.mark.skipif(not DATABASE_URL, reason="needs SYNC_TEST_DATABASE_URL")

MakeStore = Callable[[StorageLimits], SyncStore]


def empty_database() -> None:
    with psycopg.connect(DATABASE_URL, autocommit=True) as db:
        db.execute("DROP TABLE IF EXISTS sync_records, sync_images, sync_deleted_accounts")


@pytest.fixture(params=["memory", "sqlite", pytest.param("postgres", marks=needs_postgres)])
def make_store(request: pytest.FixtureRequest, tmp_path: Path) -> Iterator[MakeStore]:
    made: list[SyncStore] = []

    def make(limits: StorageLimits) -> SyncStore:
        store: SyncStore
        if request.param == "memory":
            store = InMemorySyncStore(limits)
        elif request.param == "sqlite":
            store = SqliteSyncStore(tmp_path / "sync.db", limits)
        else:
            empty_database()
            store = PostgresSyncStore(DATABASE_URL, limits)
        made.append(store)
        return store

    yield make
    for store in made:
        store.close()


@pytest.fixture
def store(make_store: MakeStore) -> SyncStore:
    return make_store(StorageLimits())


def tick() -> None:
    """Long enough for the clock to have moved.

    Windows steps its clock about every 16 ms, so two calls in a row can be
    given the same time, and a test about *later* has to make sure it is.
    """
    time.sleep(0.03)


def picture(name: str, data: bytes) -> tuple[StoredImage, bytes]:
    digest = hashlib.sha256(data).hexdigest()
    return StoredImage(name, digest, "image/png", len(data)), data


def item(item_id: str, **extra: Any) -> dict[str, Any]:
    return {"id": item_id, "name": f"item {item_id}", **extra}


def event(event_id: str) -> dict[str, Any]:
    return {"id": event_id, "type": "worn", "itemId": "tee"}


class TestStoringAndReading:
    def test_an_empty_account_pulls_nothing(self, store: SyncStore) -> None:
        batch = store.pull(ACCOUNT, since=None)
        assert batch.items == []
        assert batch.events == []

    def test_pushed_records_come_back(self, store: SyncStore) -> None:
        store.push(ACCOUNT, items=[item("tee")], events=[event("e1")])

        batch = store.pull(ACCOUNT, since=None)
        assert [i["id"] for i in batch.items] == ["tee"]
        assert [e["id"] for e in batch.events] == ["e1"]

    def test_payloads_are_returned_untouched(self, store: SyncStore) -> None:
        # The server does not know what a garment is, and must not quietly
        # reshape one. A dropped field here is data loss the client cannot see.
        original = item(
            "tee",
            composition={"cotton": 100},
            care=None,
            nested={"deep": [1, 2, {"three": True}]},
        )
        store.push(ACCOUNT, items=[original], events=[])

        assert store.pull(ACCOUNT, since=None).items == [original]

    def test_an_item_is_replaced_rather_than_duplicated(self, store: SyncStore) -> None:
        store.push(ACCOUNT, items=[item("tee", name="old")], events=[])
        store.push(ACCOUNT, items=[item("tee", name="new")], events=[])

        stored = store.pull(ACCOUNT, since=None).items
        assert len(stored) == 1
        assert stored[0]["name"] == "new"

    def test_a_record_without_an_id_is_dropped(self, store: SyncStore) -> None:
        # Without an id there is no way to replace rather than accumulate, so
        # accepting one would turn every sync into unbounded growth.
        store.push(ACCOUNT, items=[{"name": "nameless"}], events=[])
        assert store.pull(ACCOUNT, since=None).items == []

    def test_results_are_ordered_reproducibly(self, store: SyncStore) -> None:
        store.push(ACCOUNT, items=[item("b"), item("a"), item("c")], events=[])

        first = [i["id"] for i in store.pull(ACCOUNT, since=None).items]
        second = [i["id"] for i in store.pull(ACCOUNT, since=None).items]
        assert first == second


class TestAccountIsolation:
    def test_one_account_never_sees_another(self, store: SyncStore) -> None:
        # The property the whole credential design exists to provide. If this
        # ever regresses, every wardrobe on the server is readable by everyone.
        store.push(ACCOUNT, items=[item("mine")], events=[event("e1")])
        store.push(OTHER, items=[item("theirs")], events=[event("e2")])

        mine = store.pull(ACCOUNT, since=None)
        assert [i["id"] for i in mine.items] == ["mine"]
        assert [e["id"] for e in mine.events] == ["e1"]

    def test_the_same_id_in_two_accounts_does_not_collide(self, store: SyncStore) -> None:
        store.push(ACCOUNT, items=[item("tee", name="mine")], events=[])
        store.push(OTHER, items=[item("tee", name="theirs")], events=[])

        assert store.pull(ACCOUNT, since=None).items[0]["name"] == "mine"
        assert store.pull(OTHER, since=None).items[0]["name"] == "theirs"


class TestTheSinceFilter:
    def test_nothing_changed_since_a_later_cursor(self, store: SyncStore) -> None:
        store.push(ACCOUNT, items=[item("tee")], events=[])
        later = datetime.now(UTC) + timedelta(seconds=5)

        assert store.pull(ACCOUNT, since=later).items == []

    def test_everything_since_an_earlier_cursor(self, store: SyncStore) -> None:
        earlier = datetime.now(UTC) - timedelta(seconds=5)
        store.push(ACCOUNT, items=[item("tee")], events=[])

        assert len(store.pull(ACCOUNT, since=earlier).items) == 1

    def test_the_cursor_is_inclusive(self, store: SyncStore) -> None:
        # Deliberate: re-delivering a record the client already holds costs
        # nothing, because merging is idempotent. Missing one written in the
        # same millisecond as the cursor loses it permanently.
        accepted_at = store.push(ACCOUNT, items=[item("tee")], events=[])

        assert len(store.pull(ACCOUNT, since=accepted_at).items) == 1

    def test_only_what_changed_after_the_cursor(self, store: SyncStore) -> None:
        first = store.push(ACCOUNT, items=[item("old")], events=[])
        tick()
        second = store.push(ACCOUNT, items=[item("new")], events=[])
        assert second >= first

        changed = store.pull(ACCOUNT, since=second).items
        assert [i["id"] for i in changed] == ["new"]

    def test_a_naive_cursor_is_not_compared_against_an_aware_stamp(self, store: SyncStore) -> None:
        # The endpoint normalises naive input to UTC before it reaches here;
        # this pins that the store itself is only ever handed aware datetimes,
        # because comparing the two raises rather than merely being wrong.
        accepted_at = store.push(ACCOUNT, items=[item("tee")], events=[])
        assert accepted_at.tzinfo is not None
        assert store.pull(ACCOUNT, since=None).records[0].received_at.tzinfo


class TestEventsAreImmutable:
    def test_resending_an_event_does_not_move_it(self, store: SyncStore) -> None:
        # A client retrying a dropped push must not push the event forward in
        # time, or every other device is handed it again on their next pull —
        # forever, since each retry renews it.
        store.push(ACCOUNT, items=[], events=[event("e1")])
        original = store.pull(ACCOUNT, since=None).records[0].received_at

        store.push(ACCOUNT, items=[], events=[event("e1")])
        after = store.pull(ACCOUNT, since=None).records[0].received_at

        assert original == after

    def test_resending_an_event_does_not_duplicate_it(self, store: SyncStore) -> None:
        store.push(ACCOUNT, items=[], events=[event("e1")])
        store.push(ACCOUNT, items=[], events=[event("e1"), event("e2")])

        stored = store.pull(ACCOUNT, since=None).events
        assert sorted(e["id"] for e in stored) == ["e1", "e2"]

    def test_an_item_by_contrast_does_move(self, store: SyncStore) -> None:
        # Items are mutable state: a later version is a correction and must
        # reach the other devices, which means its stamp has to advance.
        store.push(ACCOUNT, items=[item("tee", name="old")], events=[])
        original = store.pull(ACCOUNT, since=None).records[0].received_at

        store.push(ACCOUNT, items=[item("tee", name="new")], events=[])
        after = store.pull(ACCOUNT, since=None).records[0].received_at

        assert after >= original


class TestDurability:
    def test_sqlite_survives_a_reopen(self, tmp_path: Path) -> None:
        # The one property the in-memory store cannot have, and the reason the
        # SQLite one exists at all.
        path = tmp_path / "sync.db"
        first = SqliteSyncStore(path)
        first.push(ACCOUNT, items=[item("tee")], events=[event("e1")])
        first.close()

        second = SqliteSyncStore(path)
        batch = second.pull(ACCOUNT, since=None)
        second.close()

        assert [i["id"] for i in batch.items] == ["tee"]
        assert [e["id"] for e in batch.events] == ["e1"]

    def test_sqlite_creates_its_parent_directory(self, tmp_path: Path) -> None:
        # A first run on a fresh deployment should not fail because `data/`
        # does not exist yet.
        store = SqliteSyncStore(tmp_path / "nested" / "deeper" / "sync.db")
        store.push(ACCOUNT, items=[item("tee")], events=[])
        assert len(store.pull(ACCOUNT, since=None).items) == 1
        store.close()


class TestTheStampIsTakenUnderTheLock:
    def test_a_push_that_waited_for_a_pull_is_newer_than_that_pull(self, store: SyncStore) -> None:
        # A push that began before a pull but was stored after it. Stamped when
        # it began, it would sit behind the cursor that pull handed out and the
        # other device would never be sent it.
        if isinstance(store, PostgresSyncStore):
            pytest.skip("its lock is the database's; see TestPostgres")
        lock = store._lock  # type: ignore[attr-defined]
        done = threading.Event()

        def push() -> None:
            store.push(ACCOUNT, items=[item("late")], events=[])
            done.set()

        with lock:
            thread = threading.Thread(target=push)
            thread.start()
            time.sleep(0.05)  # Long enough for the push to reach the lock.
            cursor = datetime.now(UTC)
        assert done.wait(5)
        thread.join()

        assert [i["id"] for i in store.pull(ACCOUNT, since=cursor).items] == ["late"]


class TestPictures:
    def test_a_picture_comes_back_as_it_was_sent(self, store: SyncStore) -> None:
        image, data = picture("tee-front", bytes(range(256)) * 20)
        store.put_image(ACCOUNT, image, data)

        assert store.image(ACCOUNT, "tee-front") == (image, data)
        assert store.images(ACCOUNT) == (image,)

    def test_a_missing_picture_is_none(self, store: SyncStore) -> None:
        assert store.image(ACCOUNT, "nothing") is None
        assert store.images(ACCOUNT) == ()

    def test_one_account_never_sees_anothers_pictures(self, store: SyncStore) -> None:
        store.put_image(ACCOUNT, *picture("front", b"mine"))
        store.put_image(OTHER, *picture("front", b"theirs"))

        found = store.image(ACCOUNT, "front")
        assert found is not None
        assert found[1] == b"mine"
        assert store.delete_image(OTHER, "front")
        assert store.image(ACCOUNT, "front") is not None

    def test_the_list_is_in_order_of_name(self, store: SyncStore) -> None:
        for name in ("b", "a-2", "B", "a_1"):
            store.put_image(ACCOUNT, *picture(name, b"x"))
        assert [i.name for i in store.images(ACCOUNT)] == ["B", "a-2", "a_1", "b"]

    def test_replacing_needs_to_know_what_is_there(self, store: SyncStore) -> None:
        # Two devices both redid one cutout. The second to arrive has not seen
        # the first's, so it must look again rather than write over it.
        first, second, third = (picture("cutout", data) for data in (b"1", b"2", b"3"))
        store.put_image(ACCOUNT, *first, expected=ABSENT)
        store.put_image(ACCOUNT, *second, expected=first[0].sha256)

        with pytest.raises(ImageConflictError):
            store.put_image(ACCOUNT, *third, expected=first[0].sha256)
        with pytest.raises(ImageConflictError):
            store.put_image(ACCOUNT, *third, expected=ABSENT)

        assert store.images(ACCOUNT) == (second[0],)

    def test_sending_what_is_already_there_is_a_retry(self, store: SyncStore) -> None:
        # The answer to the first attempt was lost on the way back.
        sent = picture("front", b"same")
        store.put_image(ACCOUNT, *sent, expected=ABSENT)
        store.put_image(ACCOUNT, *sent, expected=ABSENT)
        assert len(store.images(ACCOUNT)) == 1

    def test_deleting(self, store: SyncStore) -> None:
        image, data = picture("front", b"x")
        store.put_image(ACCOUNT, image, data)

        with pytest.raises(ImageConflictError):
            store.delete_image(ACCOUNT, "front", expected="0" * 64)
        assert store.delete_image(ACCOUNT, "front", expected=image.sha256)
        assert not store.delete_image(ACCOUNT, "front")
        assert store.images(ACCOUNT) == ()

    def test_only_one_of_many_at_once_gets_to_be_first(self, store: SyncStore) -> None:
        # Every device that saw no picture under this name sends its own.
        sent = [picture("front", str(n).encode()) for n in range(6)]
        start = threading.Barrier(len(sent))
        kept: list[StoredImage] = []
        refused: list[Exception] = []

        def send(image: StoredImage, data: bytes) -> None:
            start.wait()
            try:
                store.put_image(ACCOUNT, image, data, expected=ABSENT)
                kept.append(image)
            except ImageConflictError as error:
                refused.append(error)

        threads = [threading.Thread(target=send, args=one) for one in sent]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()

        assert len(kept) == 1
        assert len(refused) == len(sent) - 1
        assert store.images(ACCOUNT) == (kept[0],)


class TestStorageLimits:
    def test_a_picture_over_the_account_limit_is_refused(self, make_store: MakeStore) -> None:
        store = make_store(StorageLimits(account_bytes=3_000))
        store.put_image(ACCOUNT, *picture("one", b"1" * 2_000))

        with pytest.raises(StorageFullError):
            store.put_image(ACCOUNT, *picture("two", b"2" * 2_000))

        assert [i.name for i in store.images(ACCOUNT)] == ["one"]
        # Somebody else's allowance is untouched.
        store.put_image(OTHER, *picture("two", b"2" * 2_000))

    def test_the_total_counts_every_account(self, make_store: MakeStore) -> None:
        # Anybody can make up another token, so this is the limit that holds.
        store = make_store(StorageLimits(total_bytes=3_000))
        store.put_image(ACCOUNT, *picture("one", b"1" * 2_000))

        with pytest.raises(StorageFullError):
            store.put_image(OTHER, *picture("two", b"2" * 2_000))

    def test_a_push_over_the_limit_keeps_none_of_it(self, make_store: MakeStore) -> None:
        # Part of a push would be worse than none: the client would be told it
        # failed and the other devices would be sent some of it.
        store = make_store(StorageLimits(account_bytes=3_000))
        store.push(ACCOUNT, items=[item("tee", name="old")], events=[])

        with pytest.raises(StorageFullError):
            store.push(
                ACCOUNT,
                items=[item("tee", name="new"), item("big", notes="x" * 4_000)],
                events=[event("e1")],
            )

        batch = store.pull(ACCOUNT, since=None)
        assert [i["name"] for i in batch.items] == ["old"]
        assert batch.events == []

    def test_a_full_account_can_still_shrink(self, make_store: MakeStore) -> None:
        # A deleted garment is a write like any other. Refused for lack of room,
        # there would be no way to make any.
        store = make_store(StorageLimits())
        store.push(ACCOUNT, items=[item("tee", notes="x" * 4_000)], events=[])
        store._limits = StorageLimits(account_bytes=1_000)  # type: ignore[attr-defined]

        store.push(ACCOUNT, items=[item("tee", notes="x" * 2_000)], events=[])
        assert len(store.pull(ACCOUNT, since=None).items[0]["notes"]) == 2_000

    def test_the_number_of_pictures_is_limited_too(self, make_store: MakeStore) -> None:
        store = make_store(StorageLimits(account_images=1))
        store.put_image(ACCOUNT, *picture("one", b"1"))
        store.put_image(ACCOUNT, *picture("one", b"2"))  # Replacing is not adding.
        with pytest.raises(StorageFullError):
            store.put_image(ACCOUNT, *picture("two", b"1"))


class TestDeletingAnAccount:
    def test_everything_goes_and_only_theirs(self, store: SyncStore) -> None:
        for account in (ACCOUNT, OTHER):
            store.push(account, items=[item("tee")], events=[event("e1"), event("e2")])
            store.put_image(account, *picture("front", b"x"))

        assert store.delete_account(ACCOUNT) == Deleted(items=1, events=2, images=1)

        assert len(store.pull(OTHER, since=None).records) == 3
        assert len(store.images(OTHER)) == 1

    def test_the_account_is_finished_afterwards(self, store: SyncStore) -> None:
        # Another device still holding the token must be told, not allowed to
        # start putting back the part of the wardrobe it happened to change.
        store.push(ACCOUNT, items=[item("tee")], events=[])
        store.delete_account(ACCOUNT)

        with pytest.raises(AccountDeletedError):
            store.push(ACCOUNT, items=[item("tee")], events=[])
        with pytest.raises(AccountDeletedError):
            store.pull(ACCOUNT, since=None)
        with pytest.raises(AccountDeletedError):
            store.put_image(ACCOUNT, *picture("front", b"x"))

    def test_deleting_twice_is_not_an_error(self, store: SyncStore) -> None:
        store.delete_account(ACCOUNT)
        assert store.delete_account(ACCOUNT) == Deleted()


@needs_postgres
class TestPostgres:
    """What only a database that lives somewhere else can get wrong."""

    @pytest.fixture
    def postgres(self) -> Iterator[PostgresSyncStore]:
        empty_database()
        made = PostgresSyncStore(DATABASE_URL)
        yield made
        made.close()

    def test_it_survives_every_connection_being_dropped(self, postgres: PostgresSyncStore) -> None:
        # What a free database does to a server that was idle for five minutes.
        postgres.push(ACCOUNT, items=[item("tee")], events=[])
        with psycopg.connect(DATABASE_URL, autocommit=True) as db:
            dropped = db.execute(
                "SELECT pg_terminate_backend(pid) FROM pg_stat_activity "
                "WHERE pid <> pg_backend_pid() AND datname = current_database() "
                "AND backend_type = 'client backend'"
            ).fetchall()
        assert dropped

        assert len(postgres.pull(ACCOUNT, since=None).items) == 1
        postgres.push(ACCOUNT, items=[item("hat")], events=[])
        assert len(postgres.pull(ACCOUNT, since=None).items) == 2

    def test_a_connection_lost_mid_operation_is_tried_again(
        self, postgres: PostgresSyncStore
    ) -> None:
        attempts: list[int] = []

        def work(db: psycopg.Connection[tuple[Any, ...]]) -> str:
            attempts.append(1)
            if len(attempts) == 1:
                db.execute("SELECT pg_terminate_backend(pg_backend_pid())")
            row = db.execute("SELECT 'fine'").fetchone()
            assert row is not None
            return str(row[0])

        assert postgres._run(work) == "fine"
        assert len(attempts) == 2

    def test_a_push_that_waited_for_a_pull_is_newer_than_that_pull(
        self, postgres: PostgresSyncStore
    ) -> None:
        # As in the other stores, but across connections, and so across the two
        # processes that are both up while a deploy replaces one with the other.
        postgres.pull(ACCOUNT, since=None)
        done = threading.Event()

        def push() -> None:
            postgres.push(ACCOUNT, items=[item("late")], events=[])
            done.set()

        with psycopg.connect(DATABASE_URL) as db:
            PostgresSyncStore._lock(db, ACCOUNT, shared=True)
            thread = threading.Thread(target=push)
            thread.start()
            assert not done.wait(0.3)
            row = db.execute("SELECT clock_timestamp()").fetchone()
            assert row is not None
            cursor = row[0]
        assert done.wait(5)
        thread.join()

        assert [i["id"] for i in postgres.pull(ACCOUNT, since=cursor).items] == ["late"]

    def test_what_was_stored_outlives_the_process(self, postgres: PostgresSyncStore) -> None:
        postgres.push(ACCOUNT, items=[item("tee")], events=[])
        again = PostgresSyncStore(DATABASE_URL)
        try:
            assert len(again.pull(ACCOUNT, since=None).items) == 1
        finally:
            again.close()

    def test_a_record_repeated_in_one_push(self, postgres: PostgresSyncStore) -> None:
        # One statement may touch a row once, so this is settled before it runs.
        postgres.push(
            ACCOUNT,
            items=[item("tee", name="old"), item("tee", name="new")],
            events=[{**event("e1"), "n": 1}, {**event("e1"), "n": 2}],
        )
        batch = postgres.pull(ACCOUNT, since=None)
        assert [i["name"] for i in batch.items] == ["new"]
        assert [e["n"] for e in batch.events] == [1]


class TestAnUnreachableDatabase:
    def test_is_reported_without_saying_where_it_is(self, caplog: pytest.LogCaptureFixture) -> None:
        store = PostgresSyncStore(
            "postgresql://someone:hunter2@127.0.0.1:9/wardrobe", connect_timeout=0.5
        )
        try:
            with pytest.raises(StoreUnavailableError) as raised:
                store.pull(ACCOUNT, since=None)
        finally:
            store.close()
        assert "127.0.0.1" not in str(raised.value)
        assert "hunter2" not in caplog.text
        # The driver's own warnings would say where and as whom.
        assert "127.0.0.1" not in caplog.text
        assert "someone" not in caplog.text
        assert "sync database:" in caplog.text


class TestTheConnectionString:
    def test_another_machine_is_always_spoken_to_encrypted(self) -> None:
        assert "sslmode=require" in connection_info("postgresql://u:p@db.example.com/x")
        weak = connection_info("postgresql://u:p@db.example.com/x?sslmode=prefer")
        assert "sslmode=require" in weak
        full = "postgresql://u:p@db.example.com/x?sslmode=verify-full"
        assert connection_info(full) == full

    def test_this_machine_need_not_be(self) -> None:
        local = "postgresql://u:p@localhost/x"
        assert connection_info(local) == local

    def test_the_command_a_dashboard_offers_is_accepted(self) -> None:
        url = "postgresql://u:p@db.example.com/x?sslmode=require"
        assert connection_info(f" psql '{url}' ") == url

    @pytest.mark.parametrize("url", ["hunter2", "mysql://u:hunter2@h/x", "postgresql://[hunter2"])
    def test_a_wrong_one_is_refused_without_quoting_it(self, url: str) -> None:
        with pytest.raises(InvalidDatabaseUrlError) as raised:
            connection_info(url)
        assert "hunter2" not in str(raised.value)
