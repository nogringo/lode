import asyncio
import json
import logging
import time
from collections.abc import Awaitable, Callable

from websockets.asyncio.client import ClientConnection, connect
from websockets.exceptions import ConnectionClosed

log = logging.getLogger(__name__)


class _RelayLog(logging.LoggerAdapter):
    def process(self, msg, kwargs):
        return f"{self.extra['url']}: {msg}", kwargs

PAGE_LIMIT = 500
MIN_PAGE_LIMIT = 50
PAGE_TIMEOUT = 30
RATE_LIMIT_PAUSE = 30
RESUME_MARGIN = 300
RETRY_DELAY = 300

OnEvent = Callable[[dict, str], Awaitable[None]]


class Relay:
    """One relay: a live subscription from `start`, and a backfill paging back to `horizon`."""

    def __init__(self, url: str, kinds: list[int], start: int, horizon: int, on_event: OnEvent):
        self.url = url
        self.kinds = kinds
        self.horizon = horizon
        self.on_event = on_event
        self.log = _RelayLog(log, {"url": url})
        self.until = start
        self.live_since = start
        self.limit = PAGE_LIMIT
        self.backfill_done = False
        self._pages = 0
        self._page_sub: str | None = None
        self._page_started = 0.0
        self._page_count = 0
        self._page_oldest: int | None = None
        self._backfill_resume_at: float | None = None
        self._live_resume_at: float | None = None

    async def run(self) -> None:
        while True:
            try:
                async for ws in connect(
                    self.url,
                    open_timeout=15,
                    max_size=2**24,
                    ping_interval=30,
                    ping_timeout=60,
                    logger=self.log,
                ):
                    try:
                        await self._session(ws)
                    except ConnectionClosed as e:
                        self.log.info("disconnected (%s)", e)
                    finally:
                        self.live_since = int(time.time()) - RESUME_MARGIN
                        self._page_sub = None
                        self._backfill_resume_at = None
                        self._live_resume_at = None
            except Exception as e:  # connect() gives up on errors it deems fatal
                self.log.warning("%r, retrying in %d s", e, RETRY_DELAY)
                await asyncio.sleep(RETRY_DELAY)

    async def _session(self, ws: ClientConnection) -> None:
        await self._subscribe_live(ws)
        if not self.backfill_done:
            await self._request_page(ws)
        while True:
            try:
                raw = await asyncio.wait_for(ws.recv(), 5)
            except TimeoutError:
                raw = None
            if raw is not None:
                await self._handle(ws, raw)
            now = time.monotonic()
            if self._page_sub and now - self._page_started > PAGE_TIMEOUT:
                self.log.warning("backfill page timed out")
                await self._finish_page(ws)
            if self._backfill_resume_at and now >= self._backfill_resume_at:
                self._backfill_resume_at = None
                await self._request_page(ws)
            if self._live_resume_at and now >= self._live_resume_at:
                self._live_resume_at = None
                self.live_since = int(time.time()) - RESUME_MARGIN
                await self._subscribe_live(ws)

    async def _subscribe_live(self, ws: ClientConnection) -> None:
        await self._send(ws, ["REQ", "live", {"kinds": self.kinds, "since": self.live_since}])

    async def _handle(self, ws: ClientConnection, raw: str | bytes) -> None:
        try:
            msg = json.loads(raw)
        except ValueError:
            return
        if not isinstance(msg, list):
            return
        match msg:
            case ["EVENT", sub, dict() as event, *_]:
                if sub == self._page_sub:
                    self._page_count += 1
                    ts = event.get("created_at")
                    if type(ts) is int and (self._page_oldest is None or ts < self._page_oldest):
                        self._page_oldest = ts
                await self.on_event(event, self.url)
            case ["EOSE", sub, *_] if sub == self._page_sub:
                await self._finish_page(ws)
            case ["CLOSED", sub, *rest] if sub == self._page_sub:
                await self._page_closed(ws, str(rest[0]) if rest else "")
            case ["CLOSED", "live", *rest]:
                reason = str(rest[0]) if rest else ""
                if "rate-limited" in reason:
                    self._live_resume_at = time.monotonic() + RATE_LIMIT_PAUSE
                else:
                    self.log.warning("live subscription closed: %s", reason)

    async def _request_page(self, ws: ClientConnection) -> None:
        self._pages += 1
        self._page_sub = f"backfill-{self._pages}"
        self._page_count = 0
        self._page_oldest = None
        self._page_started = time.monotonic()
        query = {"kinds": self.kinds, "since": self.horizon, "until": self.until, "limit": self.limit}
        await self._send(ws, ["REQ", self._page_sub, query])

    async def _finish_page(self, ws: ClientConnection) -> None:
        sub, count, oldest = self._page_sub, self._page_count, self._page_oldest
        self._page_sub = None
        await self._send(ws, ["CLOSE", sub])
        if count == 0 or oldest is None:
            self._end_backfill("done")
        elif oldest > self.until:
            self._end_backfill("relay ignores `until`")
        else:
            # Moving to `oldest` refetches its second; stepping past it avoids looping on a full second.
            self.until = oldest if oldest < self.until else self.until - 1
            if self.until <= self.horizon:
                self._end_backfill("done")
            else:
                await self._request_page(ws)

    async def _page_closed(self, ws: ClientConnection, reason: str) -> None:
        self._page_sub = None
        if "rate-limited" in reason:
            self._backfill_resume_at = time.monotonic() + RATE_LIMIT_PAUSE
        elif "limit" in reason and self.limit > MIN_PAGE_LIMIT:
            self.limit //= 2
            await self._request_page(ws)
        else:
            self._end_backfill(f"refused: {reason}")

    def _end_backfill(self, why: str) -> None:
        self.backfill_done = True
        self.log.info("backfill %s", why)

    @staticmethod
    async def _send(ws: ClientConnection, message: list) -> None:
        await ws.send(json.dumps(message))
