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


_PROFILE_REFERENCE = re.compile(r"nostr:((?:npub|nprofile)1[02-9ac-hj-np-z]+)")
_BECH32 = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
_BECH32_GENERATOR = (0x3B6A57B2, 0x26508E6D, 0x1EA119FA, 0x3D4233DD, 0x2A1462B3)


def mentioned_pubkeys(event: dict) -> list[str]:
    """The hex pubkeys an event's content references as nostr:npub or nostr:nprofile (NIP-27), in order, without
    repeats."""
    decoded = (_profile_pubkey(match[1]) for match in _PROFILE_REFERENCE.finditer(event["content"]))
    shown = list(dict.fromkeys(pubkey for pubkey in decoded if pubkey))
    bridged = _bridged_mentions(event["tags"], shown)
    return [bridged.get(pubkey, pubkey) for pubkey in shown]


def _bridged_mentions(tags: list, shown: list[str]) -> dict[str, str]:
    """Mostr writes, for each person a bridged ActivityPub post mentions, a key nobody signs with, then lists their
    real keys after those in `p` tags, in the same order."""
    if not any(len(t) > 2 and t[0] == "proxy" and t[2] == "activitypub" for t in tags):
        return {}
    tagged = [t[1] for t in tags if len(t) > 1 and t[0] == "p"]
    if not shown or len(tagged) != 2 * len(shown) or tagged[: len(shown)] != shown:
        return {}
    return dict(zip(shown, tagged[len(shown) :]))


def _profile_pubkey(entity: str) -> str | None:
    decoded = _bech32_decode(entity)
    if decoded is None:
        return None
    prefix, data = decoded
    if prefix == "npub":
        return data.hex() if len(data) == 32 else None
    # An nprofile is TLV: its pubkey is the 32-byte value of type 0.
    i = 0
    while i + 2 <= len(data):
        kind, length = data[i], data[i + 1]
        if kind == 0 and length == 32 and i + 34 <= len(data):
            return data[i + 2 : i + 34].hex()
        i += 2 + length
    return None


def _bech32_decode(text: str) -> tuple[str, bytes] | None:
    prefix, _, rest = text.rpartition("1")
    if not prefix or len(rest) < 6:
        return None
    values = [_BECH32.find(c) for c in rest]
    if -1 in values:
        return None
    expanded = [ord(c) >> 5 for c in prefix] + [0] + [ord(c) & 31 for c in prefix]
    if _bech32_polymod(expanded + values) != 1:
        return None
    acc = bits = 0
    data = bytearray()
    for value in values[:-6]:
        acc = ((acc << 5) | value) & 0xFFF
        bits += 5
        if bits >= 8:
            bits -= 8
            data.append((acc >> bits) & 0xFF)
    if bits >= 5 or (acc << (8 - bits)) & 0xFF:
        return None
    return prefix, bytes(data)


def _bech32_polymod(values: list[int]) -> int:
    checksum = 1
    for value in values:
        top = checksum >> 25
        checksum = (checksum & 0x1FFFFFF) << 5 ^ value
        for i, generator in enumerate(_BECH32_GENERATOR):
            if (top >> i) & 1:
                checksum ^= generator
    return checksum
