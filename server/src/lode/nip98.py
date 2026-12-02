import base64
import binascii
import hashlib
import json
import threading
import time
from collections import OrderedDict

from .nostr import is_valid

KIND = 27235
# NIP-98 suggests 60 seconds either way.
MAX_AGE = 60


class Unauthorized(Exception):
    pass


def verify(header: str | None, url: str, method: str, body: bytes, now: float | None = None) -> dict:
    """Returns the NIP-98 event that authorizes this request, or raises Unauthorized. A request with a body
    must carry its hash in a `payload` tag, so a captured header cannot authorize another body."""
    now = time.time() if now is None else now
    if not header or not header.startswith("Nostr "):
        raise Unauthorized("expected an Authorization header of the form 'Nostr <base64 event>'")
    try:
        event = json.loads(base64.b64decode(header.removeprefix("Nostr ").strip(), validate=True))
    except (binascii.Error, ValueError) as e:
        raise Unauthorized("the authorization event is not base64 JSON") from e
    if not is_valid(event, now):
        raise Unauthorized("the authorization event is malformed or badly signed")
    if event["kind"] != KIND:
        raise Unauthorized(f"the authorization event must be of kind {KIND}")
    if abs(now - event["created_at"]) > MAX_AGE:
        raise Unauthorized(f"the authorization event must be created within {MAX_AGE} seconds of the request")
    tags = {}
    for tag in event["tags"]:
        if len(tag) > 1:
            tags.setdefault(tag[0], tag[1])
    if tags.get("u") != url:
        raise Unauthorized(f"the u tag must be the request URL, {url}")
    if tags.get("method", "").upper() != method.upper():
        raise Unauthorized(f"the method tag must be {method}")
    if body and tags.get("payload") != hashlib.sha256(body).hexdigest():
        raise Unauthorized("the payload tag must be the SHA-256 of the request body")
    return event


class ReplayGuard:
    """Accepts each authorization once, for as long as it could still be accepted. Keyed by signature: two
    requests signed within the same second share an event id, but BIP-340 signatures carry fresh randomness."""

    def __init__(self):
        self._seen: OrderedDict[str, float] = OrderedDict()
        self._lock = threading.Lock()

    def first_use(self, signature: str, now: float | None = None) -> bool:
        now = time.time() if now is None else now
        with self._lock:
            while self._seen and next(iter(self._seen.values())) < now - 2 * MAX_AGE:
                self._seen.popitem(last=False)
            if signature in self._seen:
                return False
            self._seen[signature] = now
            return True
