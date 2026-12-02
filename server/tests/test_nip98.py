import base64
import hashlib
import json

import pytest
from coincurve import PrivateKey

from lode.nip98 import ReplayGuard, Unauthorized, verify
from lode.nostr import compute_id

NOW = 1_800_000_000
URL = "https://feed.example/feed?limit=10"


def header(key: PrivateKey, tags: list, kind: int = 27235, created_at: int = NOW) -> str:
    event = {"pubkey": key.public_key_xonly.format().hex(), "created_at": created_at, "kind": kind, "tags": tags, "content": ""}
    event["id"] = compute_id(event["pubkey"], created_at, kind, tags, "")
    event["sig"] = key.sign_schnorr(bytes.fromhex(event["id"])).hex()
    return "Nostr " + base64.b64encode(json.dumps(event).encode()).decode()


def test_a_signed_request_names_its_signer():
    key = PrivateKey()
    event = verify(header(key, [["u", URL], ["method", "GET"]]), URL, "GET", b"", now=NOW)
    assert event["pubkey"] == key.public_key_xonly.format().hex()


@pytest.mark.parametrize(
    ("tags", "kind", "created_at"),
    [
        ([["u", "https://feed.example/feed?limit=50"], ["method", "GET"]], 27235, NOW),
        ([["u", URL], ["method", "POST"]], 27235, NOW),
        ([["u", URL], ["method", "GET"]], 1, NOW),
        ([["u", URL], ["method", "GET"]], 27235, NOW - 61),
        ([["method", "GET"]], 27235, NOW),
    ],
    ids=["other url", "other method", "other kind", "too old", "no url"],
)
def test_requests_signed_for_something_else_are_refused(tags, kind, created_at):
    with pytest.raises(Unauthorized):
        verify(header(PrivateKey(), tags, kind, created_at), URL, "GET", b"", now=NOW)


def test_a_body_must_match_its_payload_tag():
    body = b'{"views": []}'
    tags = [["u", URL], ["method", "POST"], ["payload", hashlib.sha256(body).hexdigest()]]
    key = PrivateKey()
    verify(header(key, tags), URL, "POST", body, now=NOW)
    with pytest.raises(Unauthorized):
        verify(header(key, tags), URL, "POST", b'{"views": [1]}', now=NOW)
    with pytest.raises(Unauthorized):
        verify(header(key, tags[:2]), URL, "POST", body, now=NOW)


def test_garbage_is_refused():
    for value in [None, "Bearer x", "Nostr !!!", "Nostr " + base64.b64encode(b"[1]").decode()]:
        with pytest.raises(Unauthorized):
            verify(value, URL, "GET", b"", now=NOW)


def test_each_authorization_works_once_and_is_forgotten_once_expired():
    guard = ReplayGuard()
    assert guard.first_use("a", now=NOW)
    assert not guard.first_use("a", now=NOW + 30)
    assert guard.first_use("b", now=NOW + 60)
    assert guard.first_use("a", now=NOW + 121)
