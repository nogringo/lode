import logging
import threading
import time
from collections.abc import Callable
from contextlib import asynccontextmanager
from datetime import UTC, datetime
from typing import Annotated

from fastapi import FastAPI, HTTPException, Query, Request, Response
from fastapi.concurrency import run_in_threadpool
from psycopg_pool import ConnectionPool
from pydantic import BaseModel, Field, StringConstraints

from . import nip98
from .feed import Feed, Ranked
from .texts import language_text
from .nostr import is_hex64, mentioned_pubkeys

log = logging.getLogger(__name__)

SCHEMA = """
CREATE TABLE IF NOT EXISTS served (
    viewer bytea NOT NULL,
    event_id bytea NOT NULL,
    served_at timestamptz NOT NULL DEFAULT now(),
    position integer NOT NULL,
    score real NOT NULL,
    sources text[] NOT NULL,
    PRIMARY KEY (viewer, event_id)
);
CREATE TABLE IF NOT EXISTS views (
    viewer bytea NOT NULL,
    event_id bytea NOT NULL,
    viewed_at timestamptz NOT NULL,
    dwell_ms integer NOT NULL,
    dismissed boolean NOT NULL DEFAULT false,
    shared boolean NOT NULL DEFAULT false,
    opened_profile boolean NOT NULL DEFAULT false,
    played_ms integer,
    video_ms integer,
    received_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (viewer, event_id, viewed_at)
);
-- for a table made before the columns
ALTER TABLE views ADD COLUMN IF NOT EXISTS dismissed boolean NOT NULL DEFAULT false;
ALTER TABLE views ADD COLUMN IF NOT EXISTS shared boolean NOT NULL DEFAULT false;
ALTER TABLE views ADD COLUMN IF NOT EXISTS opened_profile boolean NOT NULL DEFAULT false;
ALTER TABLE views ADD COLUMN IF NOT EXISTS played_ms integer;
ALTER TABLE views ADD COLUMN IF NOT EXISTS video_ms integer;
"""

# An item served but never viewed, because the viewer stopped scrolling, may come back after this long.
SERVED_COOLDOWN = "30 minutes"
VIEWS_PER_REQUEST = 500
VIEW_MAX_AGE = 7 * 86400
# Bot families post the same template from many keys: on a page, no two texts may start alike.
SIGNATURE_LENGTH = 24
# Bots mention hundreds of people per note; a few names are enough to read one.
MENTIONS_PER_NOTE = 20

SKIPPED = f"""
SELECT event_id FROM views WHERE viewer = %(viewer)s
UNION
SELECT event_id FROM served WHERE viewer = %(viewer)s AND served_at > now() - interval '{SERVED_COOLDOWN}'
"""
EVENT_COLUMNS = "id, pubkey, created_at, kind, tags, content, sig"
RECORD_SERVED = """
INSERT INTO served (viewer, event_id, position, score, sources) VALUES (%s, %s, %s, %s, %s)
ON CONFLICT (viewer, event_id) DO UPDATE SET
    served_at = now(), position = excluded.position, score = excluded.score, sources = excluded.sources
"""
RECORD_VIEW = """
INSERT INTO views (viewer, event_id, viewed_at, dwell_ms, dismissed, shared, opened_profile, played_ms, video_ms)
VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
ON CONFLICT DO NOTHING
"""


class Store:
    """What the feed server reads and writes in Postgres."""

    def __init__(self, pool: ConnectionPool):
        self.pool = pool
        with pool.connection() as conn:
            conn.execute(SCHEMA)

    def skipped(self, viewer: bytes) -> set[bytes]:
        """Items the viewer has seen, or was just served."""
        with self.pool.connection() as conn:
            return {row[0] for row in conn.execute(SKIPPED, {"viewer": viewer})}

    def muted(self, viewer: bytes) -> set[bytes]:
        """Pubkeys in the viewer's mute list (NIP-51, kind 10000)."""
        with self.pool.connection() as conn:
            row = conn.execute("SELECT tags FROM events WHERE replace_key = %s", (f"10000:{viewer.hex()}",)).fetchone()
        tags = row[0] if row else []
        return {bytes.fromhex(t[1]) for t in tags if len(t) > 1 and t[0] == "p" and is_hex64(t[1])}

    def events(self, ids: list[bytes]) -> dict[bytes, dict]:
        with self.pool.connection() as conn:
            rows = conn.execute(f"SELECT {EVENT_COLUMNS} FROM events WHERE id = ANY(%s)", (ids,)).fetchall()
        return {row[0]: _event(row) for row in rows}

    def profiles(self, pubkeys: set[str]) -> dict[str, dict]:
        """The latest kind 0 of each pubkey that has one, by hex pubkey."""
        keys = [f"0:{pubkey}" for pubkey in pubkeys]
        with self.pool.connection() as conn:
            rows = conn.execute(f"SELECT {EVENT_COLUMNS} FROM events WHERE replace_key = ANY(%s)", (keys,)).fetchall()
        return {row[1].hex(): _event(row) for row in rows}

    def record_served(self, viewer: bytes, ranked: list[Ranked]) -> None:
        rows = [(viewer, r.event_id, position, r.score, list(r.sources)) for position, r in enumerate(ranked)]
        with self.pool.connection() as conn, conn.cursor() as cur:
            cur.executemany(RECORD_SERVED, rows)

    def record_views(self, viewer: bytes, views: list["View"]) -> None:
        rows = [
            (
                viewer,
                bytes.fromhex(v.id),
                datetime.fromtimestamp(v.at, UTC),
                v.ms,
                v.dismissed,
                v.shared,
                v.opened_profile,
                v.played_ms,
                v.video_ms,
            )
            for v in views
        ]
        with self.pool.connection() as conn, conn.cursor() as cur:
            cur.executemany(RECORD_VIEW, rows)


def _event(row: tuple) -> dict:
    event_id, pubkey, created_at, kind, tags, content, sig = row
    return {
        "id": event_id.hex(),
        "pubkey": pubkey.hex(),
        "created_at": int(created_at.timestamp()),
        "kind": kind,
        "tags": tags,
        "content": content,
        "sig": sig.hex(),
    }


class View(BaseModel):
    id: Annotated[str, StringConstraints(pattern=r"^[0-9a-f]{64}$")]
    at: int = Field(description="when the item appeared on screen, in Unix seconds")
    ms: int = Field(ge=0, le=86_400_000, description="how long it stayed on screen, in milliseconds")
    dismissed: bool = Field(default=False, description="whether the viewer said they are not interested in it")
    shared: bool = Field(default=False, description="whether the viewer shared it")
    opened_profile: bool = Field(default=False, description="whether the viewer opened its author's profile from it")
    played_ms: int | None = Field(default=None, ge=0, le=86_400_000, description="how long its video played, replays included")
    video_ms: int | None = Field(default=None, ge=0, le=86_400_000, description="how long its video is")


class Views(BaseModel):
    views: list[View] = Field(max_length=VIEWS_PER_REQUEST)


def create_app(build_feed: Callable[[], Feed], store: Store, public_url: str | None, refresh_seconds: float) -> FastAPI:
    """`public_url` is the address clients sign in NIP-98 `u` tags, when a proxy hides it from the server."""
    guard = nip98.ReplayGuard()

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        app.state.feed = None
        stop = threading.Event()

        def refresh() -> None:
            while not stop.is_set():
                try:
                    app.state.feed = build_feed()
                except Exception:
                    log.exception("feed build failed, the previous snapshot stays")
                stop.wait(refresh_seconds)

        threading.Thread(target=refresh, name="feed-refresh", daemon=True).start()
        yield
        stop.set()

    app = FastAPI(title="Lode feed", lifespan=lifespan)

    async def authenticate(request: Request) -> bytes:
        url = str(request.url)
        if public_url:
            url = public_url.rstrip("/") + request.url.path + (f"?{request.url.query}" if request.url.query else "")
        try:
            event = nip98.verify(request.headers.get("authorization"), url, request.method, await request.body())
        except nip98.Unauthorized as e:
            raise HTTPException(401, str(e), headers={"WWW-Authenticate": "Nostr"}) from e
        if not guard.first_use(event["sig"]):
            raise HTTPException(401, "this authorization event was already used", headers={"WWW-Authenticate": "Nostr"})
        return bytes.fromhex(event["pubkey"])

    @app.get("/health")
    def health() -> dict:
        feed = app.state.feed
        return {"ready": feed is not None, "built_at": feed.built_at if feed else None}

    @app.get("/feed")
    async def get_feed(
        request: Request,
        limit: Annotated[int, Query(ge=1, le=50)] = 10,
        lang: Annotated[str, Query(max_length=100, description="the device's languages, such as fr,en-US")] = "",
        sensitive: Annotated[bool, Query(description="show content marked sensitive, as the viewer chose")] = False,
    ) -> dict:
        """The next items for the signer of the NIP-98 header, best first, with the profiles of their authors and
        of the people they mention."""
        viewer = await authenticate(request)
        feed = app.state.feed
        if feed is None:
            raise HTTPException(503, "the feed is still being built", headers={"Retry-After": "60"})
        languages = [tag.split("-")[0].strip().lower() for tag in lang.split(",") if tag.strip()]
        return await run_in_threadpool(_serve, feed, store, viewer, limit, languages, sensitive)

    @app.post("/views", status_code=204)
    async def post_views(request: Request, body: Views) -> Response:
        """Records which items the signer saw, and for how long."""
        viewer = await authenticate(request)
        now = time.time()
        if any(not now - VIEW_MAX_AGE <= v.at <= now + nip98.MAX_AGE for v in body.views):
            raise HTTPException(422, "a view's time must fall within the last 7 days")
        await run_in_threadpool(store.record_views, viewer, body.views)
        return Response(status_code=204)

    return app


def _serve(feed: Feed, store: Store, viewer: bytes, limit: int, languages: list[str], sensitive: bool = False) -> dict:
    skipped, muted = store.skipped(viewer), store.muted(viewer)
    ranked = feed.rank(viewer, int(time.time()), 3 * limit, skipped, muted, languages, sensitive)
    events = store.events([r.event_id for r in ranked])
    page, signatures = [], set()
    for r in ranked:
        event = events.get(r.event_id)
        if event is None:
            continue
        signature = language_text(event["content"], [])[:SIGNATURE_LENGTH].lower()
        if signature and signature in signatures:
            continue
        signatures.add(signature)
        page.append(r)
        if len(page) == limit:
            break
    store.record_served(viewer, page)
    notes = [events[r.event_id] for r in page]
    people = {note["pubkey"] for note in notes}
    for note in notes:
        people.update(mentioned_pubkeys(note)[:MENTIONS_PER_NOTE])
    return {"events": notes, "profiles": store.profiles(people)}
