import json
import logging
import urllib.request

from .nostr import is_hex64

log = logging.getLogger(__name__)

TIMEOUT = 60


def load(allowlist_url: str, halo_url: str) -> frozenset[str]:
    """The keys Lode reads: those reviewed one by one, and those that at least two of them follow."""
    listed = {line.strip() for line in _get(allowlist_url).decode().splitlines()}
    halo = json.loads(_get(halo_url))
    people = frozenset(key for key in listed.union(halo) if is_hex64(key))
    if not people:
        raise RuntimeError("no key in the allowlist nor in its halo")
    log.info("%d keys: %d on the list, %d in its halo", len(people), len(listed), len(halo))
    return people


def _get(url: str) -> bytes:
    with urllib.request.urlopen(url, timeout=TIMEOUT) as response:
        return response.read()
