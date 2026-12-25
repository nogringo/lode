import importlib.util
import logging
import re
import time
from functools import cache

import numpy as np
import psycopg
from pgvector import HalfVector
from pgvector.psycopg import register_vector

from .config import EMBEDDING_DIMENSIONS
from .dataset import POSITIVE
from .db import ONE_PASS_AT_A_TIME

log = logging.getLogger(__name__)

MODEL = "intfloat/multilingual-e5-small"
# e5 models expect a prefix; "query: " is the one for symmetric similarity, note against note.
PROMPT = "query: "
MAX_TOKENS = 128
MAX_CHARS = 1000
BATCH_SIZE = 256
CHUNK = 8192

SCHEMA = f"""
CREATE EXTENSION IF NOT EXISTS vector;
CREATE TABLE IF NOT EXISTS embeddings (
    event_id bytea PRIMARY KEY,
    embedding halfvec({EMBEDDING_DIMENSIONS}) NOT NULL
);
"""

PENDING = """
FROM events e
WHERE e.kind = ANY(%(content_kinds)s)
  AND NOT EXISTS (SELECT 1 FROM embeddings m WHERE m.event_id = e.id)
  AND NOT EXISTS (SELECT 1 FROM interactions i WHERE i.event_id = e.id AND i.type = 'reply')
"""

# Items someone engaged with come first: the evaluation needs them, the rest is mostly machine output.
ENGAGED = """
  AND e.id IN (
    SELECT target_id FROM interactions WHERE target_id IS NOT NULL AND type = ANY(%(positive)s)
    UNION
    SELECT a.id FROM interactions i JOIN events a ON a.replace_key = i.target_address WHERE i.type = ANY(%(positive)s)
  )
"""

RECENT = "\n  AND e.created_at > now() - make_interval(secs => %(recent)s)\n"

_URL = re.compile(r"https?://([^/\s]+)\S*")
_NOSTR_REFERENCE = re.compile(r"(nostr:)?(npub|nprofile|note|nevent|naddr)1[02-9ac-hj-np-z]{6,}")
_SPACES = re.compile(r"\s+")


def embedding_text(content: str, tags: list) -> str:
    """Title, summary and comment tags, then the content; links shrink to their domain, Nostr references go."""
    extras = [t[1] for t in tags if len(t) > 1 and t[0] in ("title", "summary", "comment")]
    text = " ".join([*extras, content])
    text = _URL.sub(lambda m: m.group(1), text)
    text = _NOSTR_REFERENCE.sub("", text)
    return _SPACES.sub(" ", text).strip()[:MAX_CHARS]


def is_installed() -> bool:
    return importlib.util.find_spec("sentence_transformers") is not None


def run(dsn: str, content_kinds: list[int], batch_size: int, limit: int | None, engaged_only: bool) -> None:
    phases = [("engaged", ENGAGED), ("other", "")][: 1 if engaged_only else 2]
    _run(dsn, {"content_kinds": content_kinds, "positive": POSITIVE}, phases, batch_size, limit)


def catch_up(dsn: str, content_kinds: list[int], recent_seconds: int) -> None:
    """Embeds what a feed needs and has no vector yet: recent items, the candidates, and engaged ones, the tastes."""
    params = {"content_kinds": content_kinds, "positive": POSITIVE, "recent": recent_seconds}
    _run(dsn, params, [("recent", RECENT), ("engaged", ENGAGED)], BATCH_SIZE, None)


@cache
def _model():
    from sentence_transformers import SentenceTransformer

    model = SentenceTransformer(MODEL)
    model.max_seq_length = MAX_TOKENS
    if model.device.type != "cpu":
        # On MPS, half precision ran 2.5x faster and matched fp32 to a cosine of 0.9997.
        model.half()
    log.info("model %s on %s", MODEL, model.device)
    return model


def _run(dsn: str, params: dict, phases: list[tuple[str, str]], batch_size: int, limit: int | None) -> None:
    with psycopg.connect(dsn, autocommit=True) as writer:
        writer.execute(ONE_PASS_AT_A_TIME, ["lode embed"])
        writer.execute(SCHEMA)
        register_vector(writer)
        for name, condition in phases:
            _embed(name, dsn, writer, PENDING + condition, params, batch_size, limit)


def _embed(name: str, dsn: str, writer: psycopg.Connection, pending: str, params: dict, batch_size: int, limit: int | None):
    with psycopg.connect(dsn) as reader:
        total = reader.execute(f"SELECT count(*) {pending}", params).fetchone()[0]
        total = min(total, limit) if limit else total
        log.info("%d %s items to embed", total, name)
        if not total:
            return
        model = _model()
        done, started = 0, time.monotonic()
        with reader.cursor(name="pending") as cur:
            cur.execute(f"SELECT e.id, e.content, e.tags {pending}", params)
            while done < total and (rows := cur.fetchmany(min(CHUNK, total - done))):
                texts = [embedding_text(content, tags) for _, content, tags in rows]
                vectors = model.encode(
                    texts, prompt=PROMPT, batch_size=batch_size, normalize_embeddings=True, show_progress_bar=False
                )
                _store(writer, [row[0] for row in rows], vectors)
                done += len(rows)
                rate = done / (time.monotonic() - started)
                log.info("%d/%d embedded, %.0f per second, %.0f min left", done, total, rate, (total - done) / rate / 60)


def _store(conn: psycopg.Connection, event_ids: list[bytes], vectors: np.ndarray) -> None:
    with conn.cursor() as cur, cur.copy("COPY embeddings (event_id, embedding) FROM STDIN WITH (FORMAT BINARY)") as copy:
        copy.set_types(["bytea", "halfvec"])
        for event_id, vector in zip(event_ids, vectors.astype(np.float16)):
            copy.write_row([event_id, HalfVector(vector)])
