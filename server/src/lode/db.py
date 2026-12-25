import logging
from dataclasses import dataclass
from datetime import UTC, datetime

import psycopg
from psycopg.types.json import Jsonb

from .interactions import extract
from .nostr import replace_key

log = logging.getLogger(__name__)

SCHEMA = """
CREATE TABLE IF NOT EXISTS events (
    id bytea PRIMARY KEY,
    pubkey bytea NOT NULL,
    kind integer NOT NULL,
    created_at timestamptz NOT NULL,
    tags jsonb NOT NULL,
    content text NOT NULL,
    sig bytea NOT NULL,
    replace_key text,
    received_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS events_replace_key ON events (replace_key) WHERE replace_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS events_kind_created_at ON events (kind, created_at);
CREATE INDEX IF NOT EXISTS events_pubkey ON events (pubkey);

CREATE TABLE IF NOT EXISTS interactions (
    event_id bytea NOT NULL,
    type text NOT NULL,
    actor bytea NOT NULL,
    target_id bytea,
    target_address text,
    target_author bytea,
    amount_msat bigint,
    created_at timestamptz NOT NULL,
    PRIMARY KEY (event_id, type)
);
CREATE INDEX IF NOT EXISTS interactions_actor ON interactions (actor);
CREATE INDEX IF NOT EXISTS interactions_target_id ON interactions (target_id);
CREATE INDEX IF NOT EXISTS interactions_target_author ON interactions (target_author);

CREATE TABLE IF NOT EXISTS seen (
    event_id bytea NOT NULL,
    relay text NOT NULL,
    PRIMARY KEY (event_id, relay)
);
"""

INSERT_EVENT = """
INSERT INTO events (id, pubkey, kind, created_at, tags, content, sig)
VALUES (%s, %s, %s, %s, %s, %s, %s)
ON CONFLICT (id) DO NOTHING
"""

# NIP-01: the newest version wins, and on equal created_at the lowest id.
UPSERT_REPLACEABLE = """
INSERT INTO events AS old (id, pubkey, kind, created_at, tags, content, sig, replace_key)
VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
ON CONFLICT (replace_key) WHERE replace_key IS NOT NULL DO UPDATE SET
    id = excluded.id,
    created_at = excluded.created_at,
    tags = excluded.tags,
    content = excluded.content,
    sig = excluded.sig,
    received_at = now()
WHERE excluded.created_at > old.created_at
   OR (excluded.created_at = old.created_at AND excluded.id < old.id)
"""

INSERT_INTERACTION = """
INSERT INTO interactions (event_id, type, actor, target_id, target_address, target_author, amount_msat, created_at)
VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
ON CONFLICT DO NOTHING
"""

# Held until the connection closes, so that a pass run by hand waits for the feed server's, and the other way round.
ONE_PASS_AT_A_TIME = "SELECT pg_advisory_lock(hashtext(%s))"

INSERT_SEEN = "INSERT INTO seen (event_id, relay) VALUES (%s, %s) ON CONFLICT DO NOTHING"


@dataclass(frozen=True)
class Received:
    event_id: str
    relay: str
    event: dict | None = None


async def connect(dsn: str) -> psycopg.AsyncConnection:
    conn = await psycopg.AsyncConnection.connect(dsn, autocommit=True)
    await conn.execute(SCHEMA)
    return conn


async def write(conn: psycopg.AsyncConnection, batch: list[Received]) -> None:
    try:
        await _write(conn, batch)
    except (psycopg.DataError, psycopg.IntegrityError):
        log.exception("batch rejected, retrying its events one by one")
        for item in batch:
            try:
                await _write(conn, [item])
            except (psycopg.DataError, psycopg.IntegrityError) as e:
                log.warning("dropped event %s: %s", item.event_id, e)


def _bytes(value: str | None) -> bytes | None:
    return bytes.fromhex(value) if value else None


async def _write(conn: psycopg.AsyncConnection, batch: list[Received]) -> None:
    regular, replaceable, interactions, seen = [], [], [], []
    for item in batch:
        seen.append((bytes.fromhex(item.event_id), item.relay))
        event = item.event
        if event is None:
            continue
        event_id = bytes.fromhex(event["id"])
        created_at = datetime.fromtimestamp(event["created_at"], UTC)
        row = (
            event_id,
            bytes.fromhex(event["pubkey"]),
            event["kind"],
            created_at,
            Jsonb(event["tags"]),
            event["content"],
            bytes.fromhex(event["sig"]),
        )
        key = replace_key(event["kind"], event["pubkey"], event["tags"])
        if key:
            replaceable.append((*row, key))
        else:
            regular.append(row)
        for i in extract(event):
            interactions.append(
                (
                    event_id,
                    i.type,
                    bytes.fromhex(i.actor),
                    _bytes(i.target_id),
                    i.target_address,
                    _bytes(i.target_author),
                    i.amount_msat,
                    created_at,
                )
            )

    async with conn.transaction():
        async with conn.cursor() as cur:
            for sql, rows in (
                (INSERT_EVENT, regular),
                (UPSERT_REPLACEABLE, replaceable),
                (INSERT_INTERACTION, interactions),
                (INSERT_SEEN, seen),
            ):
                if rows:
                    await cur.executemany(sql, rows)
