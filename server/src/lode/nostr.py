import hashlib
import json
import re
import time

from coincurve import PublicKeyXOnly

MAX_CLOCK_SKEW = 15 * 60

_HEX64 = re.compile(r"[0-9a-f]{64}")
_HEX128 = re.compile(r"[0-9a-f]{128}")


def is_hex64(value) -> bool:
    return isinstance(value, str) and _HEX64.fullmatch(value) is not None


def compute_id(pubkey: str, created_at: int, kind: int, tags: list, content: str) -> str:
    payload = json.dumps(
        [0, pubkey, created_at, kind, tags, content],
        separators=(",", ":"),
        ensure_ascii=False,
    )
    return hashlib.sha256(payload.encode()).hexdigest()


def _well_formed(event) -> bool:
    if not isinstance(event, dict):
        return False
    tags = event.get("tags")
    return (
        is_hex64(event.get("id"))
        and is_hex64(event.get("pubkey"))
        and isinstance(event.get("sig"), str)
        and _HEX128.fullmatch(event["sig"]) is not None
        and type(event.get("created_at")) is int
        and type(event.get("kind")) is int
        and 0 <= event["kind"] <= 65535
        and isinstance(event.get("content"), str)
        and isinstance(tags, list)
        and all(isinstance(t, list) and all(isinstance(v, str) for v in t) for t in tags)
    )


def is_valid(event, now: float | None = None) -> bool:
    if not _well_formed(event):
        return False
    created_at = event["created_at"]
    if created_at < 0 or created_at > (now or time.time()) + MAX_CLOCK_SKEW:
        return False
    # Postgres text and jsonb cannot hold NUL, and one such event would abort a whole batch.
    if "\x00" in event["content"] or any("\x00" in v for t in event["tags"] for v in t):
        return False
    try:
        expected = compute_id(event["pubkey"], created_at, event["kind"], event["tags"], event["content"])
        if expected != event["id"]:
            return False
        key = PublicKeyXOnly(bytes.fromhex(event["pubkey"]))
        return key.verify(bytes.fromhex(event["sig"]), bytes.fromhex(event["id"]))
    except (ValueError, UnicodeEncodeError):
        return False


def replace_key(kind: int, pubkey: str, tags: list) -> str | None:
    if kind in (0, 3) or 10000 <= kind < 20000:
        return f"{kind}:{pubkey}"
    if 30000 <= kind < 40000:
        d = next((t[1] for t in tags if len(t) > 1 and t[0] == "d"), "")
        return f"{kind}:{pubkey}:{d}"
    return None
