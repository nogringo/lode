import hashlib
import json
import time

import numpy as np
from coincurve import PrivateKey
from fastapi.testclient import TestClient
from test_candidates import DAY, WINDOW, world
from test_nip98 import header
from test_nostr import NPUB, NPUB_HEX

from lode.feed import Feed
from lode.learned import FEATURES
from lode.server import create_app


class FollowsFirst:
    def decision_function(self, x):
        return 10 * x[:, FEATURES.index("follows")] + x[:, FEATURES.index("affinity")]


class MemoryStore:
    def __init__(self, events: dict[bytes, dict]):
        self._events, self.served, self.views = events, [], []

    def skipped(self, viewer):
        return {event_id for who, event_id in self.served if who == viewer}

    def muted(self, viewer):
        return set()

    def events(self, ids):
        return {i: self._events[i] for i in ids if i in self._events}

    def profiles(self, pubkeys):
        return {pubkey: {"pubkey": pubkey, "kind": 0} for pubkey in pubkeys}

    def record_served(self, viewer, ranked):
        self.served += [(viewer, r.event_id) for r in ranked]

    def record_views(self, viewer, views):
        self.views += [(viewer, v) for v in views]


def running_server(key: PrivateKey):
    now = int(time.time())
    ds = world(origin=now - 10 * DAY)
    ds.people = np.repeat(np.arange(6, dtype=np.uint8)[:, None], 32, axis=1)
    ds.people[0] = np.frombuffer(key.public_key_xonly.format(), dtype=np.uint8)
    # Items 2 and 4 open the same way, like the posts of a bot family.
    texts = [f"a for nostr:{NPUB}", "b", "📰 In this week's issue: rates", "d", "📰 In this week's issue: rain", "f", "g", "h"]
    events = {
        ds.item_ids[i].tobytes(): {
            "id": ds.item_ids[i].tobytes().hex(),
            "pubkey": ds.people[a].tobytes().hex(),
            "content": texts[i],
            "tags": [],
        }
        for i, a in enumerate(ds.item_author)
    }
    store = MemoryStore(events)
    app = create_app(lambda: Feed(ds, FollowsFirst(), FollowsFirst(), WINDOW, now), store, None, refresh_seconds=3600)
    return app, store, ds


def authorized(key: PrivateKey, url: str, method: str = "GET", body: bytes = b"") -> dict:
    tags = [["u", url], ["method", method]] + ([["payload", hashlib.sha256(body).hexdigest()]] if body else [])
    return {"Authorization": header(key, tags, created_at=int(time.time()))}


def wait_until_ready(client: TestClient) -> None:
    deadline = time.monotonic() + 10
    while not client.get("/health").json()["ready"]:
        assert time.monotonic() < deadline
        time.sleep(0.05)


def test_the_feed_answers_signed_requests_and_never_repeats_itself():
    key = PrivateKey()
    app, store, ds = running_server(key)
    url = "http://testserver/feed?limit=2"
    with TestClient(app) as client:
        wait_until_ready(client)
        assert client.get("/feed?limit=2").status_code == 401

        headers = authorized(key, url)
        first = client.get("/feed?limit=2", headers=headers)
        assert first.status_code == 200
        first_ids = [e["id"] for e in first.json()["events"]]
        assert first_ids[0] == ds.item_ids[0].tobytes().hex()
        assert len(first_ids) == 2
        assert client.get("/feed?limit=2", headers=headers).status_code == 401

        assert set(first.json()["profiles"]) >= {e["pubkey"] for e in first.json()["events"]} | {NPUB_HEX}

        second = client.get("/feed?limit=2", headers=authorized(key, url))
        second_ids = [e["id"] for e in second.json()["events"]]
        assert second_ids and not set(first_ids) & set(second_ids)


def test_a_page_never_holds_two_texts_that_open_alike():
    key = PrivateKey()
    app, _, _ = running_server(key)
    url = "http://testserver/feed?limit=10"
    with TestClient(app) as client:
        wait_until_ready(client)
        page = client.get("/feed?limit=10", headers=authorized(key, url)).json()["events"]
    weekly = [e for e in page if e["content"].startswith("📰")]
    assert len(page) >= 3 and len(weekly) == 1


def test_views_are_recorded_for_their_signer():
    key = PrivateKey()
    app, store, _ = running_server(key)
    view = {"id": "ab" * 32, "at": int(time.time()), "ms": 1500, "shared": True, "played_ms": 2400, "video_ms": 1200}
    body = json.dumps({"views": [view]}).encode()
    with TestClient(app) as client:
        headers = authorized(key, "http://testserver/views", "POST", body) | {"Content-Type": "application/json"}
        assert client.post("/views", content=body, headers=headers).status_code == 204
        stale = json.dumps({"views": [{"id": "ab" * 32, "at": 0, "ms": 1500}]}).encode()
        headers = authorized(key, "http://testserver/views", "POST", stale) | {"Content-Type": "application/json"}
        assert client.post("/views", content=stale, headers=headers).status_code == 422
    [(viewer, recorded)] = store.views
    assert viewer == key.public_key_xonly.format()
    assert (recorded.id, recorded.ms, recorded.shared, recorded.opened_profile) == ("ab" * 32, 1500, True, False)
    assert (recorded.played_ms, recorded.video_ms) == (2400, 1200)
