import numpy as np
from test_candidates import DAY, WINDOW, with_languages, world

from lode import dataset, embed, feed, texts
from lode.evaluate import Settings
from lode.feed import Feed
from lode.learned import FEATURES


class Newest:
    """Ranks the newest first, and remembers that it was asked."""

    def __init__(self):
        self.asked = 0

    def decision_function(self, x):
        self.asked += 1
        return -x[:, FEATURES.index("age")]


def feed_of(ds):
    ds.people = np.repeat(np.arange(ds.n_people, dtype=np.uint8)[:, None], 32, axis=1)
    known, newcomers = Newest(), Newest()
    return Feed(ds, known, newcomers, WINDOW, 10 * DAY), known, newcomers


def ids(ranked):
    return [r.event_id[0] - 100 for r in ranked]


def test_only_people_nothing_is_known_of_are_ranked_as_newcomers():
    feed, known, newcomers = feed_of(world())
    feed.rank(bytes([0]) * 32, 10 * DAY, 5, set(), set())
    assert (known.asked, newcomers.asked) == (1, 0)
    feed.rank(b"\xff" * 32, 10 * DAY, 5, set(), set())
    # Person 4 writes, but follows no one and engaged with nothing.
    feed.rank(bytes([4]) * 32, 10 * DAY, 5, set(), set())
    assert (known.asked, newcomers.asked) == (1, 2)


def test_a_newcomers_page_leads_with_their_language():
    ds = with_languages(world())
    # Item 5, the newest, has no text; items 0 and 4 are older and in French.
    ds.item_lang[4] = 2
    feed, _, _ = feed_of(ds)
    page = ids(feed.rank(b"\xff" * 32, 10 * DAY, 3, set(), set(), ["fr"]))
    assert page[0] == 5 and set(page[1:]) == {0, 4}


def test_a_build_reads_new_content_before_it_loads_the_database(monkeypatch):
    steps = []
    monkeypatch.setattr(texts, "run", lambda *_: steps.append("texts"))
    monkeypatch.setattr(embed, "catch_up", lambda *_: steps.append("embed"))
    monkeypatch.setattr(dataset, "load", lambda *_, keys, embeddings: steps.append(("load", embeddings)) or world())
    monkeypatch.setattr(feed, "train", lambda *_, **__: {"trees": Newest()})
    monkeypatch.setattr(feed, "Feed", lambda *_: "feed of the new content")
    assert feed.build("", [], Settings()) == "feed of the new content"
    feed.build("", [], Settings(), embeddings=False)
    assert steps == ["texts", "embed", ("load", True), "texts", ("load", False)]
