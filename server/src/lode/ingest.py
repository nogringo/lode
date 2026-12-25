import asyncio
import logging
import math
import time
from collections import Counter, deque
from datetime import UTC, datetime

from . import db
from .interactions import extract
from .nostr import is_hex64, is_valid
from .relay import Relay

log = logging.getLogger(__name__)

BATCH_SIZE = 1000
QUEUE_SIZE = 50_000
RECENT_IDS = 500_000
REPORT_EVERY = 30
# Some relays stop answering above this.
AUTHORS_PER_REQUEST = 500
ZAP = 9735


class RecentIds:
    def __init__(self, capacity: int):
        self._ids: set[str] = set()
        self._order: deque[str] = deque()
        self._capacity = capacity

    def __contains__(self, event_id: str) -> bool:
        return event_id in self._ids

    def add(self, event_id: str) -> None:
        self._ids.add(event_id)
        self._order.append(event_id)
        if len(self._order) > self._capacity:
            self._ids.discard(self._order.popleft())


class DailyCap:
    """At most `limit` events of `kinds` per author per UTC day; other kinds always pass."""

    def __init__(self, limit: int, kinds: list[int], days: int):
        self.limit = limit
        self.kinds = set(kinds)
        self._max_days = days
        self._counts: dict[int, Counter[str]] = {}

    def allow(self, event: dict) -> bool:
        if event["kind"] not in self.kinds:
            return True
        day = event["created_at"] // 86400
        counts = self._counts.get(day)
        if counts is None:
            counts = self._counts[day] = Counter()
            if len(self._counts) > self._max_days:
                del self._counts[min(self._counts)]
        if counts[event["pubkey"]] >= self.limit:
            return False
        counts[event["pubkey"]] += 1
        return True


def filters(people: frozenset[str], kinds: list[int]) -> list[dict]:
    """What the people published, and the zaps they received: a zap receipt is signed by a wallet, not by its sender."""
    keys = sorted(people)
    chunks = [keys[i : i + AUTHORS_PER_REQUEST] for i in range(0, len(keys), AUTHORS_PER_REQUEST)]
    return [{"authors": c, "kinds": kinds} for c in chunks] + [{"#p": c, "kinds": [ZAP]} for c in chunks]


def is_from(event: dict, people: frozenset[str]) -> bool:
    if event["kind"] == ZAP:
        return any(i.actor in people for i in extract(event))
    return event["pubkey"] in people


async def run(
    dsn: str,
    relay_urls: list[str],
    people: frozenset[str],
    kinds: list[int],
    days: float,
    capped_kinds: list[int],
    per_author_per_day: int,
) -> None:
    start = int(time.time())
    horizon = start - int(days * 86400)
    queue: asyncio.Queue[db.Received] = asyncio.Queue(QUEUE_SIZE)
    recent = RecentIds(RECENT_IDS)
    capped = RecentIds(RECENT_IDS)
    cap = DailyCap(per_author_per_day, capped_kinds, math.ceil(days) + 2)
    counts: Counter[str] = Counter()

    async def on_event(event: dict, relay: str) -> None:
        event_id = event.get("id")
        if not is_hex64(event_id):
            counts["invalid"] += 1
        elif event_id in capped:
            pass
        elif event_id in recent:
            counts["duplicate"] += 1
            await queue.put(db.Received(event_id, relay))
        elif not is_valid(event):
            counts["invalid"] += 1
        elif not is_from(event, people):
            counts["stranger"] += 1
        elif not cap.allow(event):
            capped.add(event_id)
            counts["capped"] += 1
        else:
            recent.add(event_id)
            counts["new"] += 1
            await queue.put(db.Received(event_id, relay, event))

    wanted = filters(people, kinds)
    relays = [Relay(url, wanted, horizon, on_event) for url in relay_urls]
    log.info("reading %d relays, backfilling to %s", len(relays), _time(horizon))
    conn = await db.connect(dsn)
    async with conn:
        async with asyncio.TaskGroup() as tasks:
            for relay in relays:
                tasks.create_task(relay.run())
            tasks.create_task(_write(conn, queue))
            tasks.create_task(_report(relays, queue, counts))


async def _write(conn, queue: asyncio.Queue) -> None:
    while True:
        batch = [await queue.get()]
        while len(batch) < BATCH_SIZE and not queue.empty():
            batch.append(queue.get_nowait())
        await db.write(conn, batch)


async def _report(relays: list[Relay], queue: asyncio.Queue, counts: Counter) -> None:
    while True:
        await asyncio.sleep(REPORT_EVERY)
        pending = [r for r in relays if not r.backfill_done]
        backfill = "done"
        if pending:
            slowest = max(pending, key=lambda r: len(r.pages))
            backfill = f"{len(pending)} relays left, slowest {slowest.url} with {len(slowest.pages)} requests to go"
        log.info(
            "new %d, duplicate %d, capped %d, stranger %d, invalid %d, queued %d; backfill %s",
            counts["new"],
            counts["duplicate"],
            counts["capped"],
            counts["stranger"],
            counts["invalid"],
            queue.qsize(),
            backfill,
        )


def _time(ts: int) -> str:
    return datetime.fromtimestamp(ts, UTC).strftime("%Y-%m-%d %H:%M UTC")
