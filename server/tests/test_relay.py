import asyncio
import json
from collections import deque

import pytest

from lode import relay
from lode.relay import Page, Relay

FILTER = {"authors": ["a" * 64], "kinds": [1]}


class FakeRelay:
    """Answers requests from a list of timestamps, newest first, at most `cap` per page."""

    def __init__(self, times, cap=500, refuse=(), silent=False):
        self.times, self.cap, self.refuse, self.silent = sorted(times, reverse=True), cap, deque(refuse), silent
        self.requests, self._out = [], asyncio.Queue()

    async def send(self, raw):
        kind, sub, *rest = json.loads(raw)
        if kind != "REQ":
            return
        query = rest[0]
        self.requests.append(query)
        if self.silent:
            return
        if self.refuse:
            self._out.put_nowait(json.dumps(["CLOSED", sub, self.refuse.popleft()]))
            return
        found = [t for t in self.times if query["since"] <= t <= query["until"]]
        for t in found[: min(self.cap, query["limit"])]:
            self._out.put_nowait(json.dumps(["EVENT", sub, {"id": str(t), "created_at": t}]))
        self._out.put_nowait(json.dumps(["EOSE", sub]))

    async def recv(self):
        return await self._out.get()


def read(ws, filters=(FILTER,), since=0, until=10_000):
    received = []

    async def on_event(event, url):
        received.append(event["created_at"])

    reader = Relay("wss://relay.example", list(filters), since, on_event)
    reader.pages = deque(Page(f, until) for f in filters)
    asyncio.run(reader.read(ws, since))
    return received, reader


def test_pages_back_until_a_short_page():
    ws = FakeRelay(range(1, 1051))
    received, _ = read(ws)
    assert set(received) == set(range(1, 1051))
    assert len(ws.requests) == 3


def test_a_relay_that_cuts_pages_at_100_is_read_whole():
    received, _ = read(FakeRelay(range(1, 451), cap=100))
    assert set(received) == set(range(1, 451))


def test_steps_past_a_second_that_fills_a_page():
    ws = FakeRelay([500] * 600 + [400])
    received, _ = read(ws)
    assert 400 in received


def test_asks_every_filter():
    ws = FakeRelay([10])
    read(ws, filters=[{"authors": [str(i)]} for i in range(20)])
    assert sorted(int(q["authors"][0]) for q in ws.requests) == list(range(20))


def test_a_refused_limit_is_halved():
    ws = FakeRelay([10], refuse=["invalid: limit too high"])
    received, reader = read(ws)
    assert received == [10] and reader.limit == relay.PAGE_LIMIT // 2


def test_a_rate_limited_request_is_asked_again(monkeypatch):
    monkeypatch.setattr(relay, "RATE_LIMIT_PAUSE", 0)
    received, _ = read(FakeRelay([10], refuse=["rate-limited: slow down"]))
    assert received == [10]


def test_unanswered_requests_go_back_in_line_then_are_given_up(monkeypatch):
    monkeypatch.setattr(relay, "SILENCE", 0.01)
    reader = Relay("wss://relay.example", [FILTER], 0, None)
    reader.pages = deque([Page(FILTER, 100)])
    for left in (1, 1, 0):
        with pytest.raises(TimeoutError):
            asyncio.run(reader.read(FakeRelay([], silent=True), 0))
        assert len(reader.pages) == left
