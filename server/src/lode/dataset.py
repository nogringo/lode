import io
from collections.abc import Iterable, Iterator
from dataclasses import dataclass

import numpy as np
import pandas as pd
import psycopg
from scipy import sparse

from .config import EMBEDDING_DIMENSIONS

# Replies are left out: their sign is unknown and reply spam inflates them.
POSITIVE = ["reaction", "repost", "zap", "quote", "comment", "highlight"]

# Pubkeys and items are numbered inside Postgres, so only integers cross over to Python.
# Autovacuum never analyzes temp tables, and without statistics the planner picks quadratic plans.
PREPARE = [
    (
        """
        CREATE TEMP TABLE eval_items ON COMMIT DROP AS
        SELECT row_number() OVER () - 1 AS item, e.id, e.pubkey, extract(epoch FROM e.created_at)::bigint AS created
        FROM events e
        WHERE e.kind = ANY(%(content_kinds)s)
          AND NOT EXISTS (SELECT 1 FROM interactions i WHERE i.event_id = e.id AND i.type = 'reply')
        """
    ),
    "CREATE INDEX ON eval_items (id)",
    "ANALYZE eval_items",
    # An address points to the current version of an addressable event, whatever version the `e` tag names.
    (
        """
        CREATE TEMP TABLE eval_engagements ON COMMIT DROP AS
        SELECT i.actor, it.item, extract(epoch FROM i.created_at)::bigint AS ts
        FROM interactions i
        LEFT JOIN events a ON a.replace_key = i.target_address
        JOIN eval_items it ON it.id = coalesce(a.id, i.target_id)
        WHERE i.type = ANY(%(positive)s)
        """
    ),
    "ANALYZE eval_engagements",
    (
        """
        CREATE TEMP TABLE eval_follows ON COMMIT DROP AS
        SELECT e.pubkey AS follower, decode(t ->> 1, 'hex') AS followed
        FROM events e CROSS JOIN LATERAL jsonb_array_elements(e.tags) AS t
        WHERE e.kind = 3 AND t ->> 0 = 'p' AND t ->> 1 ~ '^[0-9a-f]{64}$'
        """
    ),
    (
        """
        CREATE TEMP TABLE eval_people ON COMMIT DROP AS
        SELECT row_number() OVER () - 1 AS person, pubkey FROM (
            SELECT pubkey FROM eval_items UNION SELECT actor FROM eval_engagements
            UNION SELECT follower FROM eval_follows UNION SELECT followed FROM eval_follows
        ) p
        """
    ),
    "ANALYZE eval_follows",
    "CREATE UNIQUE INDEX ON eval_people (pubkey)",
    "ANALYZE eval_people",
]

ITEMS = "SELECT p.person, it.created FROM eval_items it JOIN eval_people p USING (pubkey) ORDER BY it.item"
ITEMS_WITH_TEXTS = """
SELECT p.person, it.created, coalesce(t.lang, 'und'), coalesce(t.lookalike, false)::int, t.domain,
       coalesce(t.sensitive, false)::int, coalesce(t.payload, false)::int, coalesce(t.media, false)::int
FROM eval_items it
JOIN eval_people p USING (pubkey) LEFT JOIN texts t ON t.event_id = it.id
ORDER BY it.item
"""
ENGAGEMENTS = "SELECT p.person, e.item, e.ts FROM eval_engagements e JOIN eval_people p ON p.pubkey = e.actor"
FOLLOWS = """
SELECT a.person, b.person FROM eval_follows f
JOIN eval_people a ON a.pubkey = f.follower
JOIN eval_people b ON b.pubkey = f.followed
"""

# Only recent items (the candidates) and engaged items (the tastes) need a vector.
VECTORS = """
CREATE TEMP TABLE eval_vectors ON COMMIT DROP AS
WITH needed AS (
    SELECT item FROM eval_items WHERE created >= (SELECT max(ts) FROM eval_engagements) - %(recent)s
    UNION
    SELECT item FROM eval_engagements
)
SELECT n.item, it.created, m.embedding FROM needed n JOIN eval_items it USING (item) JOIN embeddings m ON m.event_id = it.id
"""
# Sorted by publication, so the vectors of any time window are one contiguous slice.
VECTOR_COPY = "COPY (SELECT item, embedding FROM eval_vectors ORDER BY created, item) TO STDOUT WITH (FORMAT binary)"
ITEM_IDS = "COPY (SELECT id FROM eval_items ORDER BY item) TO STDOUT WITH (FORMAT binary)"
PEOPLE = "COPY (SELECT pubkey FROM eval_people ORDER BY person) TO STDOUT WITH (FORMAT binary)"

_COPY_SIGNATURE = b"PGCOPY\n\xff\r\n\x00"
_COPY_HEADER = 19
# One binary COPY row of (bigint, halfvec): field count, then each field's length and bytes.
_VECTOR_ROW = np.dtype(
    [
        ("fields", ">i2"),
        ("item_size", ">i4"),
        ("item", ">i8"),
        ("vector_size", ">i4"),
        ("dimensions", ">u2"),
        ("unused", ">u2"),
        ("vector", ">f2", (EMBEDDING_DIMENSIONS,)),
    ]
)
# Event ids and pubkeys are all 32 bytes. Kept as uint8 rows: numpy byte strings drop trailing zero bytes.
_KEY_ROW = np.dtype([("fields", ">i2"), ("size", ">i4"), ("key", "u1", (32,))])


@dataclass
class Dataset:
    """Top-level content, positive engagements on it, and follow lists, with pubkeys as integers."""

    n_people: int
    item_author: np.ndarray
    item_created: np.ndarray
    eng_user: np.ndarray
    eng_item: np.ndarray
    eng_ts: np.ndarray
    follows: sparse.csr_matrix
    vector_index: np.ndarray | None = None
    vectors: np.ndarray | None = None
    item_ids: np.ndarray | None = None
    people: np.ndarray | None = None
    # Codes into `languages`, which holds ISO 639 codes and `und`.
    item_lang: np.ndarray | None = None
    languages: list[str] | None = None
    item_lookalike: np.ndarray | None = None
    item_sensitive: np.ndarray | None = None
    item_payload: np.ndarray | None = None
    item_media: np.ndarray | None = None
    # Codes into `domains`, the hosts of each item's first link, or -1 without a link.
    item_domain: np.ndarray | None = None
    domains: list[str] | None = None

    @property
    def n_items(self) -> int:
        return len(self.item_author)

    def followed_by(self, user: int) -> np.ndarray:
        return self.follows.indices[self.follows.indptr[user] : self.follows.indptr[user + 1]]


def load(
    dsn: str, content_kinds: list[int], recent_seconds: int, keys: bool = False, embeddings: bool = False
) -> Dataset:
    """With `keys`, also returns each item's event id and each person's pubkey, as rows of 32 bytes. With
    `embeddings`, also returns the vectors, and rankers then leave aside the items that have none."""
    with psycopg.connect(dsn) as conn, conn.cursor() as cur:
        conn.isolation_level = psycopg.IsolationLevel.REPEATABLE_READ
        params = {"content_kinds": content_kinds, "positive": POSITIVE}
        for statement in PREPARE:
            cur.execute(statement, params if "%(" in statement else None)
        n_people = cur.execute("SELECT count(*) FROM eval_people").fetchone()[0]
        if cur.execute("SELECT to_regclass('texts')").fetchone()[0] is None:
            items = _frame(cur, ITEMS, ["author", "created"])
        else:
            columns = ["author", "created", "lang", "lookalike", "domain", "sensitive", "payload", "media"]
            items = _frame(cur, ITEMS_WITH_TEXTS, columns, {"lang": "category", "domain": "category"})
        engagements = _frame(cur, ENGAGEMENTS, ["user", "item", "ts"])
        follows = _frame(cur, FOLLOWS, ["follower", "followed"])
        vector_index, vectors = _vectors(cur, len(items), recent_seconds) if embeddings else (None, None)
        item_ids, people = (_keys(cur, ITEM_IDS), _keys(cur, PEOPLE)) if keys else (None, None)
    ds = assemble(n_people, items, engagements, follows, vector_index, vectors)
    ds.item_ids, ds.people = item_ids, people
    return ds


def _vectors(cur: psycopg.Cursor, n_items: int, recent: int) -> tuple[np.ndarray | None, np.ndarray | None]:
    """Streams vectors out of a binary COPY straight into one array, with no Python object per row."""
    if cur.execute("SELECT to_regclass('embeddings')").fetchone()[0] is None:
        return None, None
    cur.execute(VECTORS, {"recent": recent})
    count = cur.execute("SELECT count(*) FROM eval_vectors").fetchone()[0]
    with cur.copy(VECTOR_COPY) as copy:
        return read_vector_copy(copy, n_items, count)


def _keys(cur: psycopg.Cursor, query: str) -> np.ndarray:
    with cur.copy(query) as copy:
        return read_key_copy(copy)


def read_vector_copy(blocks: Iterable[bytes], n_items: int, count: int) -> tuple[np.ndarray, np.ndarray]:
    """Parses a binary COPY of (item bigint, vector halfvec) rows."""
    index = np.full(n_items, -1, dtype=np.int32)
    vectors = np.empty((count, EMBEDDING_DIMENSIONS), dtype=np.float16)
    filled = 0
    for rows in _binary_rows(blocks, _VECTOR_ROW):
        assert (rows["fields"] == 2).all() and (rows["dimensions"] == EMBEDDING_DIMENSIONS).all()
        index[rows["item"]] = np.arange(filled, filled + len(rows))
        vectors[filled : filled + len(rows)] = rows["vector"]
        filled += len(rows)
    assert filled == count
    return index, vectors


def read_key_copy(blocks: Iterable[bytes]) -> np.ndarray:
    """Parses a binary COPY of one 32-byte bytea column into an (n, 32) array."""
    parts = []
    for rows in _binary_rows(blocks, _KEY_ROW):
        assert (rows["fields"] == 1).all() and (rows["size"] == 32).all()
        parts.append(rows["key"])
    return np.concatenate(parts) if parts else np.empty((0, 32), dtype=np.uint8)


def _binary_rows(blocks: Iterable[bytes], row: np.dtype) -> Iterator[np.ndarray]:
    """Yields the rows of a binary COPY whose rows all have the same size, however the stream is cut into blocks."""
    pending, header_read = bytearray(), False
    for block in blocks:
        pending += block
        if not header_read:
            if len(pending) < _COPY_HEADER:
                continue
            assert pending[:11] == _COPY_SIGNATURE
            del pending[: _COPY_HEADER + int.from_bytes(pending[15:19], "big")]
            header_read = True
        n = len(pending) // row.itemsize
        if n:
            yield np.frombuffer(bytes(pending[: n * row.itemsize]), dtype=row)
            del pending[: n * row.itemsize]
    assert bytes(pending) == b"\xff\xff"


def _frame(cur: psycopg.Cursor, query: str, columns: list[str], dtypes: dict | None = None) -> pd.DataFrame:
    buffer = io.BytesIO()
    with cur.copy(f"COPY ({query}) TO STDOUT WITH (FORMAT csv)") as copy:
        for block in copy:
            buffer.write(block)
    if buffer.tell() == 0:
        return pd.DataFrame({c: np.empty(0, np.int64) for c in columns})
    buffer.seek(0)
    return pd.read_csv(buffer, names=columns, dtype={c: np.int64 for c in columns} | (dtypes or {}))


def assemble(
    n_people: int,
    items: pd.DataFrame,
    engagements: pd.DataFrame,
    follows: pd.DataFrame,
    vector_index: np.ndarray | None = None,
    vectors: np.ndarray | None = None,
) -> Dataset:
    """Drops engagements on one's own items and keeps each user's first engagement per item."""
    item_author = items["author"].to_numpy(np.int32)
    eng = engagements[engagements["user"].to_numpy() != item_author[engagements["item"].to_numpy()]]
    eng = eng.sort_values("ts", kind="stable").drop_duplicates(["user", "item"])
    follow_matrix = sparse.csr_matrix(
        (np.ones(len(follows), dtype=bool), (follows["follower"], follows["followed"])),
        shape=(n_people, n_people),
    )
    return Dataset(
        n_people=n_people,
        item_author=item_author,
        item_created=items["created"].to_numpy(np.int64),
        eng_user=eng["user"].to_numpy(np.int32),
        eng_item=eng["item"].to_numpy(np.int32),
        eng_ts=eng["ts"].to_numpy(np.int64),
        follows=follow_matrix,
        vector_index=vector_index,
        vectors=vectors,
        item_lang=items["lang"].cat.codes.to_numpy(np.int16) if "lang" in items else None,
        languages=list(items["lang"].cat.categories) if "lang" in items else None,
        item_lookalike=items["lookalike"].to_numpy(bool) if "lookalike" in items else None,
        item_sensitive=items["sensitive"].to_numpy(bool) if "sensitive" in items else None,
        item_payload=items["payload"].to_numpy(bool) if "payload" in items else None,
        item_media=items["media"].to_numpy(bool) if "media" in items else None,
        item_domain=items["domain"].cat.codes.to_numpy(np.int32) if "domain" in items else None,
        domains=list(items["domain"].cat.categories) if "domain" in items else None,
    )
