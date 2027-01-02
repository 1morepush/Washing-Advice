"""Storage for synced wardrobes.

## The server does not know what a garment is

Records are stored as opaque JSON blobs keyed by id. Nothing here parses an
item, validates a care profile, or has an opinion about fibre percentages —
`wardrobe_core` is the single authority on what any of that means, and a second
implementation of the domain in Python would be a second thing to keep correct.

The practical payoff: adding a field to the domain requires no server change at
all. The cost: the server cannot reject nonsense, so a corrupted client can
push corrupted data. That trade is right for a relay whose clients are all the
same codebase, and wrong the moment third parties write to it.

## Server time, not client time

Every row carries a `received_at` stamped by the server, and `since` filters on
that rather than on the client's own timestamps. Two devices in different
timezones with drifting clocks would otherwise silently skip changes: a device
whose clock runs five minutes fast marks its cursor into the future and never
sees anything written in that window.

`since` is deliberately inclusive. Re-delivering a record the client already
has costs nothing — merging is idempotent by construction, which is the whole
premise of the sync engine — while *missing* one written in the same
millisecond as the cursor loses data permanently. Given the choice between
sending too much and losing something, this sends too much.

## Photographs

Pictures are kept beside the records, one per *name*, each with the SHA-256 of
its bytes. They are not inside the records because an app old enough not to
know about them would drop the reference the next time it saved the garment.
Names rather than hashes alone, because a cutout can be made again under the
name it had, and the other device has to be able to see that it changed.

## A wiped account stays wiped

Deleting an account leaves a marker saying so, and the account answers nothing
afterwards. Without it, a second device still holding the token would carry on
sending whatever it changed next into an account that had forgotten the rest:
half a wardrobe, looking synced. A new token starts a new account.
"""

from __future__ import annotations

import json
import sqlite3
import threading
from collections.abc import Iterable
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, Literal, Protocol

RecordKind = Literal["item", "event"]


@dataclass(frozen=True, slots=True)
class SyncRecord:
    """One stored row: an opaque payload and the metadata needed to route it."""

    id: str
    kind: RecordKind
    payload: dict[str, Any]
    received_at: datetime


@dataclass(frozen=True, slots=True)
class StoredBatch:
    """What a pull returns."""

    records: tuple[SyncRecord, ...] = ()
    server_time: datetime = field(default_factory=lambda: datetime.now(UTC))

    @property
    def items(self) -> list[dict[str, Any]]:
        return [r.payload for r in self.records if r.kind == "item"]

    @property
    def events(self) -> list[dict[str, Any]]:
        return [r.payload for r in self.records if r.kind == "event"]


@dataclass(frozen=True, slots=True)
class StoredImage:
    """What is known about one picture without reading its bytes."""

    name: str
    sha256: str
    content_type: str
    size: int


@dataclass(frozen=True, slots=True)
class Deleted:
    """What wiping an account removed."""

    items: int = 0
    events: int = 0
    images: int = 0


@dataclass(frozen=True, slots=True)
class StorageLimits:
    """How much may be kept. 0 turns a limit off.

    `total_bytes` is across every account: anybody can make up a token, so a
    limit per account alone would let one person fill the database by making up
    several.
    """

    account_bytes: int = 0
    total_bytes: int = 0
    account_images: int = 0


class SyncStoreError(Exception):
    """A store refused or could not do something. Messages are safe to show."""


class AccountDeletedError(SyncStoreError):
    """This account was wiped. Its token is finished."""

    def __init__(self) -> None:
        super().__init__(
            "This synced wardrobe was deleted from the server. "
            "Set up sync again with a new token to start a fresh one."
        )


class StorageFullError(SyncStoreError):
    """Keeping this would go over a storage limit. Nothing was kept."""


class ImageConflictError(SyncStoreError):
    """The picture under this name is not the one the client thought it was."""


class StoreUnavailableError(SyncStoreError):
    """The database could not be reached."""

    def __init__(self) -> None:
        super().__init__("The sync database could not be reached. Try again shortly.")


ABSENT = ""
"""For `expected`: there must be no picture under the name yet."""

ROW_OVERHEAD = 200
"""Counted against the limits for every row, so that a million tiny records are
not free."""


def check_limits(limits: StorageLimits, *, account: int, total: int, before: int) -> None:
    """Refuses a write that took an account over a limit.

    `account` and `total` are as they would be *after* the write. A write that
    does not grow the account is always allowed: a deletion is a write too, and
    refusing one because storage is full would leave no way to empty it.
    """
    if account <= before:
        return
    if limits.account_bytes and account > limits.account_bytes:
        raise StorageFullError("This wardrobe has reached the server's storage limit.")
    if limits.total_bytes and total > limits.total_bytes:
        raise StorageFullError("The server's sync storage is full.")


def check_image_count(limits: StorageLimits, count: int) -> None:
    """`count` is how many pictures the account would hold after adding one."""
    if limits.account_images and count > limits.account_images:
        raise StorageFullError("This wardrobe has reached the server's limit on photographs.")


def check_expected(expected: str | None, current: str | None, new: str) -> None:
    """Compare-and-swap for a picture.

    Two devices can both decide to replace the same cutout. The second to
    arrive decided it from a list that is now out of date, so it is refused and
    looks again rather than writing over what it never saw. Sending what is
    already there is a retry, and always fine.
    """
    if expected is None or current == new:
        return
    if (current or ABSENT) != expected:
        raise ImageConflictError("The picture changed on the server since it was last listed.")


class SyncStore(Protocol):
    """Per-account storage for synced records and their photographs.

    Every method but `delete_account` raises `AccountDeletedError` for an
    account that was wiped.
    """

    def pull(self, account: str, since: datetime | None) -> StoredBatch:
        """Everything for `account` changed at or after `since`.

        `None` means everything, which is what a fresh install asks for.
        """
        ...

    def push(
        self,
        account: str,
        items: list[dict[str, Any]],
        events: list[dict[str, Any]],
    ) -> datetime:
        """Stores records and returns the server time they were accepted at.

        All of them or, when a limit is reached, none of them.
        """
        ...

    def images(self, account: str) -> tuple[StoredImage, ...]:
        """Every picture the account has, by name, without the bytes."""
        ...

    def image(self, account: str, name: str) -> tuple[StoredImage, bytes] | None: ...

    def put_image(
        self,
        account: str,
        image: StoredImage,
        data: bytes,
        *,
        expected: str | None = None,
    ) -> None:
        """Keeps a picture, replacing any under the same name.

        `expected` is the SHA-256 the caller believes is there now, `ABSENT` if
        it believes nothing is, or None to not care.
        """
        ...

    def delete_image(self, account: str, name: str, *, expected: str | None = None) -> bool:
        """Forgets a picture. False when there was none."""
        ...

    def delete_account(self, account: str) -> Deleted:
        """Removes everything the account has and retires it. Safe to repeat."""
        ...

    def close(self) -> None: ...


def _batches(
    items: list[dict[str, Any]],
    events: list[dict[str, Any]],
) -> tuple[tuple[RecordKind, list[dict[str, Any]]], ...]:
    """The two kinds, typed, so the literals are not merely `str`."""
    return (("item", items), ("event", events))


def _record_id(payload: dict[str, Any]) -> str | None:
    """The record's own id, or None when the payload has no usable one.

    The single field the server does insist on. Without an id there is no way
    to replace a record rather than accumulate duplicates of it, which would
    turn every sync into unbounded growth.
    """
    value = payload.get("id")
    return value if isinstance(value, str) and value else None


class InMemorySyncStore:
    """Holds everything in a dict. For tests, and for a disposable server.

    Not only a test double: as with the repositories in `wardrobe_core`, this is
    the readable definition of what the operations mean, and the SQLite version
    is checked against it by a shared contract suite.
    """

    def __init__(self, limits: StorageLimits | None = None) -> None:
        self._limits = limits or StorageLimits()
        self._rows: dict[str, dict[tuple[RecordKind, str], SyncRecord]] = {}
        self._images: dict[str, dict[str, tuple[StoredImage, bytes]]] = {}
        self._deleted: set[str] = set()
        self._lock = threading.Lock()

    def pull(self, account: str, since: datetime | None) -> StoredBatch:
        now = datetime.now(UTC)
        with self._lock:
            self._check_live(account)
            rows = list(self._rows.get(account, {}).values())

        selected = [r for r in rows if since is None or r.received_at >= since]
        # Oldest first, then by id, so a pull is reproducible. An unordered
        # result would make two identical syncs look different in a diff and
        # make any pagination added later incorrect.
        selected.sort(key=lambda r: (r.received_at, r.kind, r.id))
        return StoredBatch(records=tuple(selected), server_time=now)

    def push(
        self,
        account: str,
        items: list[dict[str, Any]],
        events: list[dict[str, Any]],
    ) -> datetime:
        with self._lock:
            self._check_live(account)
            # Stamped once the lock is held, never before. A push that took its
            # time and then waited here while a pull ran would be stored with a
            # time *before* that pull's cursor, and the device that pulled
            # would never be sent it.
            now = datetime.now(UTC)
            before = self._used(account)
            # Written to a copy, so that going over a limit changes nothing.
            bucket = dict(self._rows.get(account, {}))
            for kind, payloads in _batches(items, events):
                for payload in payloads:
                    record_id = _record_id(payload)
                    if record_id is None:
                        continue
                    key = (kind, record_id)
                    if kind == "event" and key in bucket:
                        # Events are immutable facts. Re-sending one is a retry,
                        # not a correction, so the first arrival is kept and its
                        # `received_at` is not disturbed — otherwise a client
                        # retrying a dropped push would repeatedly move the
                        # record forward and re-deliver it to every other device.
                        continue
                    bucket[key] = SyncRecord(
                        id=record_id,
                        kind=kind,
                        payload=payload,
                        received_at=now,
                    )
            grown = _records_size(bucket.values()) - _records_size(
                self._rows.get(account, {}).values()
            )
            check_limits(
                self._limits,
                account=before + grown,
                total=self._used_by_everyone() + grown,
                before=before,
            )
            self._rows[account] = bucket
        return now

    def images(self, account: str) -> tuple[StoredImage, ...]:
        with self._lock:
            self._check_live(account)
            held = self._images.get(account, {})
            return tuple(held[name][0] for name in sorted(held))

    def image(self, account: str, name: str) -> tuple[StoredImage, bytes] | None:
        with self._lock:
            self._check_live(account)
            return self._images.get(account, {}).get(name)

    def put_image(
        self,
        account: str,
        image: StoredImage,
        data: bytes,
        *,
        expected: str | None = None,
    ) -> None:
        with self._lock:
            self._check_live(account)
            held = self._images.setdefault(account, {})
            current = held.get(image.name)
            check_expected(expected, current[0].sha256 if current else None, image.sha256)
            if current is None:
                check_image_count(self._limits, len(held) + 1)
            before = self._used(account)
            grown = image.size - current[0].size if current else image.size + ROW_OVERHEAD
            check_limits(
                self._limits,
                account=before + grown,
                total=self._used_by_everyone() + grown,
                before=before,
            )
            held[image.name] = (image, data)

    def delete_image(self, account: str, name: str, *, expected: str | None = None) -> bool:
        with self._lock:
            self._check_live(account)
            held = self._images.get(account, {})
            current = held.get(name)
            if current is None:
                return False
            if expected is not None and current[0].sha256 != expected:
                raise ImageConflictError("The picture changed on the server.")
            del held[name]
            return True

    def delete_account(self, account: str) -> Deleted:
        with self._lock:
            rows = self._rows.pop(account, {})
            images = self._images.pop(account, {})
            self._deleted.add(account)
            return Deleted(
                items=sum(1 for kind, _ in rows if kind == "item"),
                events=sum(1 for kind, _ in rows if kind == "event"),
                images=len(images),
            )

    def close(self) -> None:
        self._rows.clear()
        self._images.clear()

    def _check_live(self, account: str) -> None:
        if account in self._deleted:
            raise AccountDeletedError

    def _used(self, account: str) -> int:
        return _records_size(self._rows.get(account, {}).values()) + sum(
            image.size + ROW_OVERHEAD for image, _ in self._images.get(account, {}).values()
        )

    def _used_by_everyone(self) -> int:
        return sum(self._used(account) for account in {*self._rows, *self._images})


def _records_size(records: Iterable[SyncRecord]) -> int:
    return sum(len(json.dumps(r.payload)) + ROW_OVERHEAD for r in records)


_SCHEMA = """
CREATE TABLE IF NOT EXISTS records (
    account     TEXT NOT NULL,
    kind        TEXT NOT NULL,
    id          TEXT NOT NULL,
    payload     TEXT NOT NULL,
    received_at TEXT NOT NULL,
    PRIMARY KEY (account, kind, id)
);
CREATE INDEX IF NOT EXISTS idx_records_pull
    ON records (account, received_at);
CREATE TABLE IF NOT EXISTS images (
    account      TEXT NOT NULL,
    name         TEXT NOT NULL,
    sha256       TEXT NOT NULL,
    content_type TEXT NOT NULL,
    size         INTEGER NOT NULL,
    data         BLOB NOT NULL,
    PRIMARY KEY (account, name)
);
CREATE TABLE IF NOT EXISTS deleted_accounts (
    account    TEXT PRIMARY KEY,
    deleted_at TEXT NOT NULL
);
"""


class SqliteSyncStore:
    """The durable store.

    Uses the standard library rather than an async driver, and the endpoints
    that call it are declared `def` rather than `async def` so FastAPI runs them
    in a threadpool. Adding an async database driver would buy throughput this
    service does not need and cost a dependency it would then have to keep.
    """

    def __init__(self, path: str | Path, limits: StorageLimits | None = None) -> None:
        self._limits = limits or StorageLimits()
        self._path = Path(path)
        if self._path.parent != Path():
            self._path.parent.mkdir(parents=True, exist_ok=True)
        # `check_same_thread=False` because FastAPI's threadpool hands requests
        # to whichever worker is free; every access is serialised by the lock
        # below, which is what actually makes that safe.
        self._db = sqlite3.connect(str(self._path), check_same_thread=False)
        self._db.row_factory = sqlite3.Row
        self._lock = threading.Lock()
        with self._lock:
            self._db.executescript(_SCHEMA)
            # WAL so a long pull does not block a concurrent push.
            self._db.execute("PRAGMA journal_mode=WAL")
            self._db.commit()

    def pull(self, account: str, since: datetime | None) -> StoredBatch:
        now = datetime.now(UTC)
        sql = "SELECT kind, id, payload, received_at FROM records WHERE account = ?"
        params: list[Any] = [account]
        if since is not None:
            sql += " AND received_at >= ?"
            params.append(_to_text(since))
        sql += " ORDER BY received_at, kind, id"

        with self._lock:
            self._check_live(account)
            rows = self._db.execute(sql, params).fetchall()

        return StoredBatch(
            records=tuple(
                SyncRecord(
                    id=row["id"],
                    kind=row["kind"],
                    payload=json.loads(row["payload"]),
                    received_at=_from_text(row["received_at"]),
                )
                for row in rows
            ),
            server_time=now,
        )

    def push(
        self,
        account: str,
        items: list[dict[str, Any]],
        events: list[dict[str, Any]],
    ) -> datetime:
        # The connection as a context manager is one transaction: committed if
        # the block finishes, rolled back if anything in it raises.
        with self._lock, self._db:
            self._check_live(account)
            # See `InMemorySyncStore.push`: inside the lock, never before it.
            now = datetime.now(UTC)
            stamp = _to_text(now)
            before = self._used(account)
            for kind, payloads in _batches(items, events):
                for payload in payloads:
                    record_id = _record_id(payload)
                    if record_id is None:
                        continue
                    if kind == "event":
                        # See the note in `InMemorySyncStore.push`: an event is
                        # an immutable fact and the first arrival wins.
                        self._db.execute(
                            "INSERT OR IGNORE INTO records "
                            "(account, kind, id, payload, received_at) "
                            "VALUES (?, ?, ?, ?, ?)",
                            (account, kind, record_id, json.dumps(payload), stamp),
                        )
                    else:
                        self._db.execute(
                            "INSERT INTO records "
                            "(account, kind, id, payload, received_at) "
                            "VALUES (?, ?, ?, ?, ?) "
                            "ON CONFLICT (account, kind, id) DO UPDATE SET "
                            "payload = excluded.payload, "
                            "received_at = excluded.received_at",
                            (account, kind, record_id, json.dumps(payload), stamp),
                        )
            self._check_limits(account, before)

        return now

    def images(self, account: str) -> tuple[StoredImage, ...]:
        with self._lock:
            self._check_live(account)
            rows = self._db.execute(
                "SELECT name, sha256, content_type, size FROM images "
                "WHERE account = ? ORDER BY name",
                (account,),
            ).fetchall()
        return tuple(StoredImage(*row) for row in rows)

    def image(self, account: str, name: str) -> tuple[StoredImage, bytes] | None:
        with self._lock:
            self._check_live(account)
            row = self._db.execute(
                "SELECT name, sha256, content_type, size, data FROM images "
                "WHERE account = ? AND name = ?",
                (account, name),
            ).fetchone()
        return None if row is None else (StoredImage(*row[:4]), bytes(row[4]))

    def put_image(
        self,
        account: str,
        image: StoredImage,
        data: bytes,
        *,
        expected: str | None = None,
    ) -> None:
        with self._lock, self._db:
            self._check_live(account)
            current = self._sha256_of(account, image.name)
            check_expected(expected, current, image.sha256)
            if current is None:
                (held,) = self._db.execute(
                    "SELECT COUNT(*) FROM images WHERE account = ?", (account,)
                ).fetchone()
                check_image_count(self._limits, held + 1)
            before = self._used(account)
            self._db.execute(
                "INSERT INTO images (account, name, sha256, content_type, size, data) "
                "VALUES (?, ?, ?, ?, ?, ?) "
                "ON CONFLICT (account, name) DO UPDATE SET "
                "sha256 = excluded.sha256, content_type = excluded.content_type, "
                "size = excluded.size, data = excluded.data",
                (account, image.name, image.sha256, image.content_type, image.size, data),
            )
            self._check_limits(account, before)

    def delete_image(self, account: str, name: str, *, expected: str | None = None) -> bool:
        with self._lock, self._db:
            self._check_live(account)
            current = self._sha256_of(account, name)
            if current is None:
                return False
            if expected is not None and current != expected:
                raise ImageConflictError("The picture changed on the server.")
            self._db.execute("DELETE FROM images WHERE account = ? AND name = ?", (account, name))
            return True

    def delete_account(self, account: str) -> Deleted:
        with self._lock, self._db:
            counts = dict(
                self._db.execute(
                    "SELECT kind, COUNT(*) FROM records WHERE account = ? GROUP BY kind",
                    (account,),
                ).fetchall()
            )
            self._db.execute("DELETE FROM records WHERE account = ?", (account,))
            images = self._db.execute("DELETE FROM images WHERE account = ?", (account,)).rowcount
            self._db.execute(
                "INSERT OR IGNORE INTO deleted_accounts (account, deleted_at) VALUES (?, ?)",
                (account, _to_text(datetime.now(UTC))),
            )
        return Deleted(items=counts.get("item", 0), events=counts.get("event", 0), images=images)

    # The helpers below are all called with the lock held.

    def _check_live(self, account: str) -> None:
        row = self._db.execute(
            "SELECT 1 FROM deleted_accounts WHERE account = ?", (account,)
        ).fetchone()
        if row is not None:
            raise AccountDeletedError

    def _sha256_of(self, account: str, name: str) -> str | None:
        row = self._db.execute(
            "SELECT sha256 FROM images WHERE account = ? AND name = ?", (account, name)
        ).fetchone()
        return None if row is None else str(row[0])

    def _used(self, account: str | None) -> int:
        """Bytes counted against an account's limit, or everyone's for None."""
        where, params = ("", ()) if account is None else (" WHERE account = ?", (account,) * 2)
        row = self._db.execute(
            f"SELECT (SELECT COALESCE(SUM(LENGTH(payload) + {ROW_OVERHEAD}), 0)"
            f" FROM records{where})"
            f" + (SELECT COALESCE(SUM(size + {ROW_OVERHEAD}), 0) FROM images{where})",
            params,
        ).fetchone()
        return int(row[0])

    def _check_limits(self, account: str, before: int) -> None:
        check_limits(
            self._limits,
            account=self._used(account),
            total=self._used(None) if self._limits.total_bytes else 0,
            before=before,
        )

    def close(self) -> None:
        with self._lock:
            self._db.close()


def _to_text(moment: datetime) -> str:
    """ISO-8601 in UTC.

    Stored as text rather than as a unix number so the rows are readable in a
    console, and always normalised to UTC so string ordering is time ordering —
    which is what the index depends on.
    """
    return moment.astimezone(UTC).isoformat()


def _from_text(text: str) -> datetime:
    parsed = datetime.fromisoformat(text)
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=UTC)
