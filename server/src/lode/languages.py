import logging
import re
import time
from functools import cache

import psycopg

log = logging.getLogger(__name__)

UNDETERMINED = "und"
MIN_SCORE = 0.5
CHUNK = 20000

SCHEMA = """
CREATE TABLE IF NOT EXISTS languages (
    event_id bytea PRIMARY KEY,
    lang text NOT NULL
);
"""

PENDING = """
FROM events e
WHERE e.kind = ANY(%(content_kinds)s)
  AND NOT EXISTS (SELECT 1 FROM languages l WHERE l.event_id = e.id)
  AND NOT EXISTS (SELECT 1 FROM interactions i WHERE i.event_id = e.id AND i.type = 'reply')
"""

_URL = re.compile(r"https?://\S+")
_NOSTR_REFERENCE = re.compile(r"(nostr:)?(npub|nprofile|note|nevent|naddr)1[02-9ac-hj-np-z]{6,}")
_SHORTCODE = re.compile(r":[\w+-]+:")
_SPACES = re.compile(r"\s+")
# fastText reads a Japanese sentence holding a few English words as English; kana and hangul settle it.
_KANA = re.compile(r"[぀-ヿ]")
_HANGUL = re.compile(r"[가-힯]")


def language_text(content: str, tags: list) -> str:
    """Title, summary and text, without links, Nostr references or custom emoji, which carry no language."""
    extras = [t[1] for t in tags if len(t) > 1 and t[0] in ("title", "summary")]
    text = " ".join([*extras, content])
    for pattern in (_URL, _NOSTR_REFERENCE, _SHORTCODE):
        text = pattern.sub(" ", text)
    return _SPACES.sub(" ", text).strip()[:1000]


@cache
def _detector():
    from fast_langdetect import LangDetectConfig, LangDetector

    # The default reads 80 characters and logs every text it cuts.
    return LangDetector(LangDetectConfig(max_input_length=500, model="lite"))


def detect(text: str) -> str:
    """ISO 639 code of the text's language, or `und` when it has too little text to tell."""
    if _KANA.search(text):
        return "ja"
    if _HANGUL.search(text):
        return "ko"
    if not text:
        return UNDETERMINED
    best = _detector().detect(text, model="lite")[0]
    return best["lang"] if best["score"] >= MIN_SCORE else UNDETERMINED


def run(dsn: str, content_kinds: list[int]) -> None:
    params = {"content_kinds": content_kinds}
    with psycopg.connect(dsn, autocommit=True) as writer, psycopg.connect(dsn) as reader:
        writer.execute(SCHEMA)
        total = reader.execute(f"SELECT count(*) {PENDING}", params).fetchone()[0]
        log.info("%d items without a language", total)
        done, started = 0, time.monotonic()
        with reader.cursor(name="pending") as cur:
            cur.execute(f"SELECT e.id, e.content, e.tags {PENDING}", params)
            while rows := cur.fetchmany(CHUNK):
                with writer.cursor() as out, out.copy("COPY languages (event_id, lang) FROM STDIN") as copy:
                    for event_id, content, tags in rows:
                        copy.write_row((event_id, detect(language_text(content, tags))))
                done += len(rows)
                log.info("%d/%d detected, %.0f per second", done, total, done / (time.monotonic() - started))
