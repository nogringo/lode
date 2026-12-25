import json
import logging
import re
import time
from functools import cache

import psycopg

from .db import ONE_PASS_AT_A_TIME

log = logging.getLogger(__name__)

UNDETERMINED = "und"
MIN_SCORE = 0.5
CHUNK = 20000
MAX_DETECTED = 500

SCHEMA = """
CREATE TABLE IF NOT EXISTS texts (
    event_id bytea PRIMARY KEY,
    lang text NOT NULL,
    lookalike boolean NOT NULL,
    domain text,
    sensitive boolean NOT NULL,
    payload boolean NOT NULL,
    media boolean
);
-- A table made before the media column has its rows read again.
ALTER TABLE texts ADD COLUMN IF NOT EXISTS media boolean;
"""

PENDING = """
FROM events e
WHERE e.kind = ANY(%(content_kinds)s)
  AND NOT EXISTS (SELECT 1 FROM texts t WHERE t.event_id = e.id AND t.media IS NOT NULL)
  AND NOT EXISTS (SELECT 1 FROM interactions i WHERE i.event_id = e.id AND i.type = 'reply')
"""

_URL = re.compile(r"https?://\S+")
_LINK = re.compile(r"""https?://[^\s<>"'`]+""")
_MEDIA_LINK = re.compile(
    r"https?://[^/?#]+/[^?#]*\.(jpe?g|png|gif|webp|avif|heic|mp4|mov|webm|m3u8|m4v)([?#].*)?", re.IGNORECASE
)
# NIP-68 pictures and NIP-71 videos.
_MEDIA_KINDS = {20, 21, 22, 34235, 34236}
_HOST = re.compile(r"https?://([^/\s?#:]+)")
_WORD = re.compile(r"\w+")
_LATIN = re.compile(r"[A-Za-z]")
_ADULT_TOPICS = {"nsfw", "porn", "nude", "nudity", "lewd", "r18"}
_SENSITIVE_TEXT = re.compile(r"#(nsfw|porn|nude|nudity|lewd|r18)\b|:nsfw:|🔞|sensitive=true", re.IGNORECASE)
# Greek, Cyrillic, Armenian, Cherokee and Coptic letters that pass for Latin ones.
_LOOKALIKE = re.compile(r"[\u0370-\u03ff\u0400-\u04ff\u0530-\u058f\u13a0-\u13ff\u2c80-\u2cff\uab70-\uabbf]")
_NOSTR_REFERENCE = re.compile(r"(nostr:)?(npub|nprofile|note|nevent|naddr)1[02-9ac-hj-np-z]{6,}")
_SHORTCODE = re.compile(r":[\w+-]+:")
_SPACES = re.compile(r"\s+")
_TOKEN = re.compile(r"[A-Za-z0-9+/=_.:?-]{32,}")
_DIGIT = re.compile(r"[0-9]")
# fastText reads a Japanese sentence holding a few English words as English; kana and hangul settle it.
_KANA = re.compile(r"[぀-ヿ]")
_HANGUL = re.compile(r"[가-힯]")
_HAN = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff]")
_LETTER = re.compile(r"[^\W\d_]")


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

    # The default reads 80 characters.
    return LangDetector(LangDetectConfig(max_input_length=MAX_DETECTED, model="lite"))


def detect(text: str) -> str:
    """ISO 639 code of the text's language, or `und` when it has too little text to tell."""
    if _KANA.search(text):
        return "ja"
    if _HANGUL.search(text):
        return "ko"
    if not text:
        return UNDETERMINED
    # Cut here, since the detector logs every text it has to cut.
    best = _detector().detect(text[:MAX_DETECTED], model="lite")[0]
    if best["score"] < MIN_SCORE:
        return UNDETERMINED
    # fastText reads some Chinese as French or German, but knows Japanese written without kana.
    if best["lang"] not in ("ja", "ko") and _is_mostly_han(text):
        return "zh"
    return best["lang"]


def _is_mostly_han(text: str) -> bool:
    return 2 * len(_HAN.findall(text)) > len(_LETTER.findall(text))


def has_lookalikes(text: str) -> bool:
    """Whether a word mixes Latin letters with letters of another alphabet that look like them, as in "ᎩΟur"."""
    return any(_LATIN.search(word) and _LOOKALIKE.search(word) for word in _WORD.findall(text))


def is_sensitive(content: str, tags: list) -> bool:
    """Marked sensitive by its author or their software: a content warning (NIP-36, or a NIP-32 label), an adult
    topic, the 🔞 sign, or media flagged sensitive, as the Misskey bridge does."""
    for tag in tags:
        if tag and tag[0] == "content-warning":
            return True
        if len(tag) > 1 and (tag[0], tag[1]) == ("L", "content-warning"):
            return True
        if len(tag) > 1 and tag[0] == "t" and tag[1].lower() in _ADULT_TOPICS:
            return True
    return _SENSITIVE_TEXT.search(content) is not None


def is_payload(content: str) -> bool:
    """Machine output posted as a note: a JSON document, or one long token of base64, hex and the like, as apps
    publish for presence, signaling and encrypted messages. Links and Nostr references are not payloads."""
    text = content.strip()
    if text.startswith(("{", "[")):
        try:
            json.loads(text)
        except (ValueError, RecursionError):
            return False
        return True
    if "://" in text or _NOSTR_REFERENCE.fullmatch(text):
        return False
    return _TOKEN.fullmatch(text) is not None and _DIGIT.search(text) is not None


def has_media(kind: int, content: str, tags: list) -> bool:
    """Whether it carries a picture or a video: a picture or video kind, an `imeta` tag (NIP-92), or a link to an
    image or video file, as the app tells them."""
    if kind in _MEDIA_KINDS or any(tag and tag[0] == "imeta" for tag in tags):
        return True
    return any(_MEDIA_LINK.fullmatch(link.rstrip(".,;:!?)]")) for link in _LINK.findall(content))


def link_domain(content: str) -> str | None:
    """The host of the first link, without `www.`."""
    match = _HOST.search(content)
    return match.group(1).lower().removeprefix("www.") if match else None


def run(dsn: str, content_kinds: list[int]) -> None:
    params = {"content_kinds": content_kinds}
    with psycopg.connect(dsn, autocommit=True) as writer, psycopg.connect(dsn) as reader:
        writer.execute(ONE_PASS_AT_A_TIME, ["lode texts"])
        writer.execute(SCHEMA)
        total = reader.execute(f"SELECT count(*) {PENDING}", params).fetchone()[0]
        log.info("%d items to read", total)
        done, started = 0, time.monotonic()
        with reader.cursor(name="pending") as cur:
            cur.execute(f"SELECT e.id, e.kind, e.content, e.tags {PENDING}", params)
            while rows := cur.fetchmany(CHUNK):
                columns = "event_id, lang, lookalike, domain, sensitive, payload, media"
                with writer.transaction(), writer.cursor() as out:
                    out.execute("DELETE FROM texts WHERE event_id = ANY(%s)", [[row[0] for row in rows]])
                    with out.copy(f"COPY texts ({columns}) FROM STDIN") as copy:
                        for event_id, kind, content, tags in rows:
                            text = language_text(content, tags)
                            read = (detect(text), has_lookalikes(text), link_domain(content), is_sensitive(content, tags))
                            copy.write_row((event_id, *read, is_payload(content), has_media(kind, content, tags)))
                done += len(rows)
                log.info("%d/%d read, %.0f per second", done, total, done / (time.monotonic() - started))
