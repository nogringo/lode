import json

from lode.ingest import AUTHORS_PER_REQUEST, DailyCap, filters, is_from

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


def test_filters_ask_for_what_people_publish_and_the_zaps_they_receive():
    people = frozenset(f"{i:064x}" for i in range(AUTHORS_PER_REQUEST + 1))
    published, received = filters(people, [1, 7])[:2], filters(people, [1, 7])[2:]
    assert [len(f["authors"]) for f in published] == [AUTHORS_PER_REQUEST, 1]
    assert all(f["kinds"] == [1, 7] for f in published)
    assert {key for f in received for key in f["#p"]} == people
    assert all(f["kinds"] == [9735] for f in received)


def test_a_zap_counts_for_its_sender_not_for_the_wallet_that_signs_it():
    wallet, sender, recipient = "d" * 64, A, B
    zap = {"pubkey": wallet, "kind": 9735, "content": "", "created_at": 1}
    zap["tags"] = [["p", recipient], ["description", json.dumps({"pubkey": sender})]]
    assert is_from(zap, frozenset({sender}))
    assert not is_from(zap, frozenset({wallet, recipient}))


def test_only_people_on_the_lists_are_kept():
    assert is_from(note(A), frozenset({A}))
    assert not is_from(note(B), frozenset({A}))
