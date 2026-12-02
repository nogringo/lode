import asyncio
import json
import logging

import psycopg
from websockets.asyncio.client import ClientConnection, connect

from . import db
from .nostr import is_valid

log = logging.getLogger(__name__)

AUTHORS_PER_REQUEST = 100
TIMEOUT = 30
ATTEMPTS = 5
RATE_LIMIT_PAUSE = 10

ACTORS = "SELECT DISTINCT encode(actor, 'hex') FROM interactions"


async def run(dsn: str, relays: list[str], kinds: list[int]) -> None:
    """Fetches the latest profile and lists of everyone who engaged with something, whenever they were published."""
    with psycopg.connect(dsn) as conn:
        pubkeys = [row[0] for row in conn.execute(ACTORS)]
    batches = [pubkeys[i : i + AUTHORS_PER_REQUEST] for i in range(0, len(pubkeys), AUTHORS_PER_REQUEST)]
    log.info("fetching lists of %d pubkeys in %d requests per relay", len(pubkeys), len(batches))
    conn = await db.connect(dsn)
    async with conn:
        lock = asyncio.Lock()

        async def store(events: list[dict], relay: str) -> None:
            valid = [db.Received(e["id"], relay, e) for e in events if is_valid(e)]
            async with lock:
                await db.write(conn, valid)

        await asyncio.gather(*(_fetch(url, batches, kinds, store) for url in relays))


async def _fetch(url: str, batches: list[list[str]], kinds: list[int], store) -> None:
    pending = list(batches)
    for attempt in range(ATTEMPTS):
        try:
            async with connect(url, open_timeout=15, max_size=2**24) as ws:
                while pending:
                    events = await _request(ws, pending[0], kinds)
                    if events is None:
                        await asyncio.sleep(RATE_LIMIT_PAUSE)
                        continue
                    await store(events, url)
                    pending.pop(0)
                    done = len(batches) - len(pending)
                    if done % 100 == 0:
                        log.info("%s: %d/%d requests", url, done, len(batches))
            log.info("%s: done", url)
            return
        except Exception as e:
            log.warning("%s: %r, attempt %d/%d", url, e, attempt + 1, ATTEMPTS)
            await asyncio.sleep(5)
    log.warning("%s: gave up with %d requests left", url, len(pending))


async def _request(ws: ClientConnection, authors: list[str], kinds: list[int]) -> list[dict] | None:
    """Returns the events, or None when the relay asks to slow down."""
    await ws.send(json.dumps(["REQ", "lists", {"kinds": kinds, "authors": authors, "limit": len(authors) * len(kinds)}]))
    events = []
    while True:
        msg = json.loads(await asyncio.wait_for(ws.recv(), TIMEOUT))
        if not isinstance(msg, list) or len(msg) < 2 or msg[1] != "lists":
            continue
        if msg[0] == "EVENT" and len(msg) > 2 and isinstance(msg[2], dict):
            events.append(msg[2])
        elif msg[0] == "EOSE":
            await ws.send(json.dumps(["CLOSE", "lists"]))
            return events
        elif msg[0] == "CLOSED":
            reason = str(msg[2]) if len(msg) > 2 else ""
            if "rate-limited" in reason:
                return None
            raise RuntimeError(f"request refused: {reason}")
