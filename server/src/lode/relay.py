import asyncio
import json
import logging
import time
from collections import deque
from collections.abc import Awaitable, Callable
from dataclasses import dataclass

from websockets.asyncio.client import ClientConnection, connect

log = logging.getLogger(__name__)


class _RelayLog(logging.LoggerAdapter):
    def process(self, msg, kwargs):
        return f"{self.extra['url']}: {msg}", kwargs


PAGE_LIMIT = 500
MIN_PAGE_LIMIT = 50
# No relay cuts a page shorter than this, so a page with fewer events is the last one.
FULL_PAGE = 100
REQUESTS_AT_ONCE = 8
SILENCE = 30
ATTEMPTS = 3
RATE_LIMIT_PAUSE = 30
RETRY_DELAY, LONGEST_RETRY_DELAY = 5, 600
SWEEP_EVERY = 600
# Relays receive some events late, so each sweep looks back a little before the last one.
OVERLAP = 3600

OnEvent = Callable[[dict, str], Awaitable[None]]


@dataclass
class Page:
    """One request: the events of `filter` up to `until`, newest first."""

    filter: dict
    until: int
    count: int = 0
    oldest: int | None = None
    attempts: int = 0

    def next(self, since: int, limit: int) -> "Page | None":
        if self.oldest is None or self.oldest > self.until or self.count < min(FULL_PAGE, limit):
            return None
        # Moving to `oldest` refetches its second; stepping past it avoids looping on a full second.
        until = self.oldest if self.oldest < self.until else self.until - 1
        return Page(self.filter, until) if until > since else None


class Relay:
    """One relay, read in sweeps: each asks every filter for what came since the last, the first back to `horizon`."""

    def __init__(self, url: str, filters: list[dict], horizon: int, on_event: OnEvent):
        self.url = url
        self.filters = filters
        self.horizon = horizon
        self.on_event = on_event
        self.log = _RelayLog(log, {"url": url})
        self.limit = PAGE_LIMIT
        self.backfill_done = False
        self.pages: deque[Page] = deque()
        self._requests = 0

    async def run(self) -> None:
        since = self.horizon
        while True:
            started = int(time.time())
            await self._sweep(since, started)
            if not self.backfill_done:
                self.backfill_done = True
                self.log.info("backfill done")
            since = started - OVERLAP
            await asyncio.sleep(max(0, started + SWEEP_EVERY - time.time()))

    async def _sweep(self, since: int, until: int) -> None:
        self.pages = deque(Page(f, until) for f in self.filters)
        delay = RETRY_DELAY
        while self.pages:
            left = len(self.pages)
            try:
                async with connect(
                    self.url,
                    open_timeout=15,
                    max_size=2**24,
                    ping_interval=30,
                    ping_timeout=60,
                    logger=self.log,
                ) as ws:
                    await self.read(ws, since)
            except Exception as e:
                delay = RETRY_DELAY if len(self.pages) < left else min(2 * delay, LONGEST_RETRY_DELAY)
                self.log.warning("%r, %d requests left, retrying in %d s", e, len(self.pages), delay)
                await asyncio.sleep(delay)

    async def read(self, ws: ClientConnection, since: int) -> None:
        """Asks for every page, a few at once. When the connection drops, the unanswered ones go back in line."""
        asked: dict[str, Page] = {}
        try:
            while self.pages or asked:
                while self.pages and len(asked) < REQUESTS_AT_ONCE:
                    self._requests += 1
                    sub, page = f"lode-{self._requests}", self.pages.popleft()
                    asked[sub] = page
                    query = {**page.filter, "since": since, "until": page.until, "limit": self.limit}
                    await self._send(ws, ["REQ", sub, query])
                await self._handle(ws, await asyncio.wait_for(ws.recv(), SILENCE), asked, since)
        finally:
            for page in asked.values():
                if page.attempts + 1 < ATTEMPTS:
                    self.pages.append(Page(page.filter, page.until, attempts=page.attempts + 1))
                else:
                    self.log.warning("gave up on a request after %d attempts", ATTEMPTS)

    async def _handle(self, ws: ClientConnection, raw: str | bytes, asked: dict[str, Page], since: int) -> None:
        try:
            msg = json.loads(raw)
        except ValueError:
            return
        match msg:
            case ["EVENT", str() as sub, dict() as event, *_] if sub in asked:
                page, ts = asked[sub], event.get("created_at")
                page.count += 1
                if type(ts) is int and (page.oldest is None or ts < page.oldest):
                    page.oldest = ts
                await self.on_event(event, self.url)
            case ["EOSE", str() as sub, *_] if sub in asked:
                page = asked.pop(sub)
                await self._send(ws, ["CLOSE", sub])
                if following := page.next(since, self.limit):
                    self.pages.appendleft(following)
            case ["CLOSED", str() as sub, *rest] if sub in asked:
                await self._refused(asked.pop(sub), str(rest[0]) if rest else "")

    async def _refused(self, page: Page, reason: str) -> None:
        retry = Page(page.filter, page.until, attempts=page.attempts)
        if "rate-limited" in reason:
            self.pages.appendleft(retry)
            await asyncio.sleep(RATE_LIMIT_PAUSE)
        elif "limit" in reason and self.limit > MIN_PAGE_LIMIT:
            self.limit //= 2
            self.pages.appendleft(retry)
        else:
            self.log.warning("request refused: %s", reason)

    @staticmethod
    async def _send(ws: ClientConnection, message: list) -> None:
        await ws.send(json.dumps(message))
