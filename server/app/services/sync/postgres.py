"""The sync store on a hosted Postgres.

For a host with no disk of its own. Render's free plan loses its filesystem
every time the service sleeps, so anything kept there is gone by morning; a
free hosted Postgres (Neon, for one) keeps it instead. The operations mean
exactly what `InMemorySyncStore` says they mean, and the same contract suite
runs against all three.

## Connections that go quiet

Neon stops a free database after five idle minutes and every open connection
dies with it. So connections are tested as they are taken from the pool and
given up before they reach that age, and an operation whose connection breaks
underneath it is tried once more. Every operation here is safe to repeat.

It works through Neon's pooled address as well as the direct one. That pooler
hands the server connection to somebody else after each transaction, so nothing
here relies on a session: the locks are transaction locks and no statement is
prepared.

## One account at a time

Two processes can be up at once — a deploy starts the new one before the old
one stops — so a lock inside this process is not enough to keep the promise in
`InMemorySyncStore.push`, that a push stored after a pull is never stamped
before it. The lock is Postgres's, per account, and the clock is Postgres's too.

The connection string is a credential. Nothing here logs it or lets it into an
error, including the errors about it being wrong.
"""

from __future__ import annotations

import json
import logging
import threading
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any, TypeVar

import psycopg
from psycopg import Connection
from psycopg.conninfo import conninfo_to_dict, make_conninfo
from psycopg_pool import ConnectionPool

from app.services.sync.store import (
    ROW_OVERHEAD,
    AccountDeletedError,
    Deleted,
    ImageConflictError,
    RecordKind,
    StorageFullError,
    StorageLimits,
    StoredBatch,
    StoredImage,
    StoreUnavailableError,
    SyncRecord,
    _batches,
    _record_id,
    check_expected,
    check_image_count,
    check_limits,
)

logger = logging.getLogger(__name__)

# The pool's own warnings name the host, the user and the database. What went
# wrong is logged here instead, by class, in `_run`.
logging.getLogger("psycopg.pool").setLevel(logging.CRITICAL)

T = TypeVar("T")

_SCHEMA = """
CREATE TABLE IF NOT EXISTS sync_records (
    account     TEXT NOT NULL,
    kind        TEXT NOT NULL,
    id          TEXT NOT NULL,
    payload     TEXT NOT NULL,
    received_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (account, kind, id)
);
CREATE INDEX IF NOT EXISTS idx_sync_records_pull
    ON sync_records (account, received_at);
CREATE TABLE IF NOT EXISTS sync_images (
    account      TEXT NOT NULL,
    name         TEXT NOT NULL,
    sha256       TEXT NOT NULL,
    content_type TEXT NOT NULL,
    size         INTEGER NOT NULL,
    data         BYTEA NOT NULL,
    PRIMARY KEY (account, name)
);
CREATE TABLE IF NOT EXISTS sync_deleted_accounts (
    account    TEXT PRIMARY KEY,
    deleted_at TIMESTAMPTZ NOT NULL
);
"""

_SCHEMA_LOCK = 7_203_114
"""Any fixed number: two processes creating the tables at once would collide."""

_LOCAL_HOSTS = {"", "localhost", "127.0.0.1", "::1"}


class InvalidDatabaseUrlError(ValueError):
    """`SYNC_DATABASE_URL` is not a connection string. Never quotes it."""

    def __init__(self) -> None:
        super().__init__("SYNC_DATABASE_URL is not a valid Postgres connection string.")


def connection_info(url: str) -> str:
    """Checks a pasted connection string and insists on encryption.

    A provider's dashboard offers `psql 'postgresql://…'` as readily as the
    address by itself, so that is accepted too. A database on another machine is
    never spoken to in the clear, whatever the string leaves unsaid.
    """
    cleaned = url.strip().removeprefix("psql ").strip().strip("'\"")
    if not cleaned.startswith(("postgres://", "postgresql://")):
        raise InvalidDatabaseUrlError
    try:
        parts = conninfo_to_dict(cleaned)
    except psycopg.Error:
        # `from None`: the parser's own message quotes what it could not parse.
        raise InvalidDatabaseUrlError from None
    host = str(parts.get("host") or "")
    encrypted = parts.get("sslmode") in {"require", "verify-ca", "verify-full"}
    if host not in _LOCAL_HOSTS and not host.startswith("/") and not encrypted:
        return make_conninfo(cleaned, sslmode="require")
    return cleaned


class PostgresSyncStore:
    """The durable store for a server with no disk.

    Connects on first use rather than on construction, so a database that is
    asleep or briefly down never stops the rest of the service from starting.
    """

    def __init__(
        self,
        url: str,
        limits: StorageLimits | None = None,
        *,
        connect_timeout: float = 20.0,
    ) -> None:
        self._limits = limits or StorageLimits()
        self._ready = False
        self._setup = threading.Lock()
        self._pool: ConnectionPool[Connection[tuple[Any, ...]]] = ConnectionPool(
            connection_info(url),
            # None kept open when nobody is syncing: an open connection would
            # keep a free database from sleeping, and use up its hours.
            min_size=0,
            max_size=4,
            max_idle=120,
            max_lifetime=1_800,
            timeout=connect_timeout,
            reconnect_timeout=connect_timeout,
            check=ConnectionPool.check_connection,
            kwargs={"prepare_threshold": None, "connect_timeout": 10},
            open=False,
            name="sync",
        )

    # --- Records ------------------------------------------------------------

    def pull(self, account: str, since: datetime | None) -> StoredBatch:
        def work(db: Connection[tuple[Any, ...]]) -> StoredBatch:
            # Shared, so pulls do not wait for each other, but one does wait for
            # a push in progress. Otherwise that push, already stamped and not
            # yet visible, would fall behind the cursor this hands out.
            now = self._enter(db, account, shared=True)
            rows = db.execute(
                "SELECT kind, id, payload, received_at FROM sync_records "
                "WHERE account = %s AND (%s::timestamptz IS NULL OR received_at >= %s) "
                'ORDER BY received_at, kind, id COLLATE "C"',
                (account, since, since),
            ).fetchall()
            return StoredBatch(
                records=tuple(
                    SyncRecord(
                        id=record_id,
                        kind=kind,
                        payload=json.loads(payload),
                        received_at=received_at.astimezone(UTC),
                    )
                    for kind, record_id, payload, received_at in rows
                ),
                server_time=now,
            )

        return self._run(work)

    def push(
        self,
        account: str,
        items: list[dict[str, Any]],
        events: list[dict[str, Any]],
    ) -> datetime:
        def work(db: Connection[tuple[Any, ...]]) -> datetime:
            now = self._enter(db, account)
            before = self._used(db, account)
            for kind, payloads in _batches(items, events):
                self._store(db, account, kind, payloads, now)
            self._check_limits(db, account, before)
            return now

        return self._run(work)

    @staticmethod
    def _store(
        db: Connection[tuple[Any, ...]],
        account: str,
        kind: RecordKind,
        payloads: list[dict[str, Any]],
        now: datetime,
    ) -> None:
        # One statement for the whole batch: the database is across a network,
        # and a round trip for each of five hundred records takes many seconds.
        # It may name a row only once, so repeats are settled here by the rule
        # the other stores apply in order: an item's last, an event's first.
        rows: dict[str, str] = {}
        for payload in payloads:
            record_id = _record_id(payload)
            if record_id is None or (kind == "event" and record_id in rows):
                continue
            rows[record_id] = json.dumps(payload)
        if not rows:
            return
        conflict = (
            "DO NOTHING"
            if kind == "event"
            else "DO UPDATE SET payload = excluded.payload, received_at = excluded.received_at"
        )
        db.execute(
            "INSERT INTO sync_records (account, kind, id, payload, received_at) "
            "SELECT %s, %s, r.id, r.payload, %s "
            "FROM unnest(%s::text[], %s::text[]) AS r (id, payload) "
            f"ON CONFLICT (account, kind, id) {conflict}",
            (account, kind, now, list(rows), list(rows.values())),
        )

    # --- Pictures -----------------------------------------------------------

    def images(self, account: str) -> tuple[StoredImage, ...]:
        def work(db: Connection[tuple[Any, ...]]) -> tuple[StoredImage, ...]:
            self._enter(db, account, shared=True)
            rows = db.execute(
                "SELECT name, sha256, content_type, size FROM sync_images "
                'WHERE account = %s ORDER BY name COLLATE "C"',
                (account,),
            ).fetchall()
            return tuple(StoredImage(*row) for row in rows)

        return self._run(work)

    def image(self, account: str, name: str) -> tuple[StoredImage, bytes] | None:
        def work(db: Connection[tuple[Any, ...]]) -> tuple[StoredImage, bytes] | None:
            self._enter(db, account, shared=True)
            row = db.execute(
                "SELECT name, sha256, content_type, size, data FROM sync_images "
                "WHERE account = %s AND name = %s",
                (account, name),
                binary=True,
            ).fetchone()
            return None if row is None else (StoredImage(*row[:4]), bytes(row[4]))

        return self._run(work)

    def put_image(
        self,
        account: str,
        image: StoredImage,
        data: bytes,
        *,
        expected: str | None = None,
    ) -> None:
        def work(db: Connection[tuple[Any, ...]]) -> None:
            self._enter(db, account)
            current = self._sha256_of(db, account, image.name)
            check_expected(expected, current, image.sha256)
            if current is None:
                held = _one(
                    db.execute("SELECT COUNT(*) FROM sync_images WHERE account = %s", (account,))
                )
                check_image_count(self._limits, int(held) + 1)
            before = self._used(db, account)
            db.execute(
                "INSERT INTO sync_images (account, name, sha256, content_type, size, data) "
                "VALUES (%s, %s, %s, %s, %s, %b) "
                "ON CONFLICT (account, name) DO UPDATE SET "
                "sha256 = excluded.sha256, content_type = excluded.content_type, "
                "size = excluded.size, data = excluded.data",
                (account, image.name, image.sha256, image.content_type, image.size, data),
            )
            self._check_limits(db, account, before)

        self._run(work)

    def delete_image(self, account: str, name: str, *, expected: str | None = None) -> bool:
        def work(db: Connection[tuple[Any, ...]]) -> bool:
            self._enter(db, account)
            current = self._sha256_of(db, account, name)
            if current is None:
                return False
            if expected is not None and current != expected:
                raise ImageConflictError("The picture changed on the server.")
            db.execute("DELETE FROM sync_images WHERE account = %s AND name = %s", (account, name))
            return True

        return self._run(work)

    # --- The account --------------------------------------------------------

    def delete_account(self, account: str) -> Deleted:
        def work(db: Connection[tuple[Any, ...]]) -> Deleted:
            self._lock(db, account)
            counted: list[tuple[str, int]] = [
                (str(kind), int(count))
                for kind, count in db.execute(
                    "SELECT kind, COUNT(*) FROM sync_records WHERE account = %s GROUP BY kind",
                    (account,),
                )
            ]
            counts = dict(counted)
            db.execute("DELETE FROM sync_records WHERE account = %s", (account,))
            images = db.execute("DELETE FROM sync_images WHERE account = %s", (account,)).rowcount
            db.execute(
                "INSERT INTO sync_deleted_accounts (account, deleted_at) "
                "VALUES (%s, clock_timestamp()) ON CONFLICT DO NOTHING",
                (account,),
            )
            return Deleted(
                items=counts.get("item", 0), events=counts.get("event", 0), images=images
            )

        return self._run(work)

    def close(self) -> None:
        self._pool.close()

    # --- Inside a transaction -----------------------------------------------

    @staticmethod
    def _lock(db: Connection[tuple[Any, ...]], account: str, *, shared: bool = False) -> None:
        function = "pg_advisory_xact_lock_shared" if shared else "pg_advisory_xact_lock"
        db.execute(f"SELECT {function}(hashtextextended(%s, 0))", (account,))

    def _enter(
        self, db: Connection[tuple[Any, ...]], account: str, *, shared: bool = False
    ) -> datetime:
        """Takes the account's lock, then the time, and refuses a wiped account.

        In that order, and as separate statements: each sees the database as it
        is when it starts, so what was committed while waiting is visible.
        """
        self._lock(db, account, shared=shared)
        row = db.execute(
            "SELECT clock_timestamp(), "
            "EXISTS (SELECT 1 FROM sync_deleted_accounts WHERE account = %s)",
            (account,),
        ).fetchone()
        assert row is not None
        now, deleted = row
        if deleted:
            raise AccountDeletedError
        assert isinstance(now, datetime)
        return now.astimezone(UTC)

    @staticmethod
    def _sha256_of(db: Connection[tuple[Any, ...]], account: str, name: str) -> str | None:
        row = db.execute(
            "SELECT sha256 FROM sync_images WHERE account = %s AND name = %s", (account, name)
        ).fetchone()
        return None if row is None else str(row[0])

    @staticmethod
    def _used(db: Connection[tuple[Any, ...]], account: str | None) -> int:
        """Bytes counted against an account's limit, or everyone's for None."""
        return int(
            _one(
                db.execute(
                    "SELECT (SELECT COALESCE(SUM(octet_length(payload) + %(row)s), 0) "
                    "        FROM sync_records "
                    "        WHERE %(account)s::text IS NULL OR account = %(account)s) "
                    "     + (SELECT COALESCE(SUM(size + %(row)s), 0) FROM sync_images "
                    "        WHERE %(account)s::text IS NULL OR account = %(account)s)",
                    {"row": ROW_OVERHEAD, "account": account},
                )
            )
        )

    def _check_limits(self, db: Connection[tuple[Any, ...]], account: str, before: int) -> None:
        check_limits(
            self._limits,
            account=self._used(db, account),
            total=self._used(db, None) if self._limits.total_bytes else 0,
            before=before,
        )

    # --- Getting a connection -----------------------------------------------

    def _run(self, work: Callable[[Connection[tuple[Any, ...]]], T]) -> T:
        """Runs `work` in one transaction, again if the connection dropped.

        `check` catches a connection that died while idle. The second attempt is
        for one that dies in the moment between being checked and being used.
        """
        for attempt in (1, 2):
            try:
                return self._attempt(work)
            except psycopg.errors.DiskFull:
                # The provider's own ceiling, met before ours.
                raise StorageFullError("The server's sync storage is full.") from None
            except psycopg.OperationalError as error:
                # The class only. Its message can name the host and the user.
                logger.warning("sync database: %s (attempt %d)", type(error).__name__, attempt)
        raise StoreUnavailableError

    def _attempt(self, work: Callable[[Connection[tuple[Any, ...]]], T]) -> T:
        self._prepare()
        # Commits when the block finishes and rolls back if it raises.
        with self._pool.connection() as db:
            return work(db)

    def _prepare(self) -> None:
        if not self._ready:
            with self._setup:
                self._create_tables()

    def _create_tables(self) -> None:
        """Called with the setup lock held, so a second caller finds it done."""
        if self._ready:
            return
        self._pool.open()
        with self._pool.connection() as db:
            db.execute("SELECT pg_advisory_xact_lock(%s)", (_SCHEMA_LOCK,))
            db.execute(_SCHEMA)
        self._ready = True


def _one(cursor: psycopg.Cursor[tuple[Any, ...]]) -> Any:
    row = cursor.fetchone()
    assert row is not None
    return row[0]
