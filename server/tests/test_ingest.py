from lode.ingest import DailyCap

DAY = 86400
A, B = "a" * 64, "b" * 64


def note(pubkey=A, created_at=100 * DAY, kind=1):
    return {"pubkey": pubkey, "created_at": created_at, "kind": kind}


def test_cap_stops_an_author_at_the_limit():
    cap = DailyCap(2, [1], days=3)
    assert [cap.allow(note()) for _ in range(3)] == [True, True, False]


def test_cap_counts_each_author_separately():
    cap = DailyCap(1, [1], days=3)
    assert cap.allow(note(A))
    assert cap.allow(note(B))
    assert not cap.allow(note(A))


def test_cap_resets_each_utc_day():
    cap = DailyCap(1, [1], days=3)
    assert cap.allow(note(created_at=100 * DAY + DAY - 1))
    assert cap.allow(note(created_at=101 * DAY))


def test_uncapped_kinds_always_pass():
    cap = DailyCap(1, [1], days=3)
    assert all(cap.allow(note(kind=7)) for _ in range(5))


def test_cap_forgets_the_oldest_day():
    cap = DailyCap(1, [1], days=2)
    assert cap.allow(note(created_at=100 * DAY))
    cap.allow(note(created_at=101 * DAY))
    cap.allow(note(created_at=102 * DAY))
    assert cap.allow(note(created_at=100 * DAY))
