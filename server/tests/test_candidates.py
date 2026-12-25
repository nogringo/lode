import numpy as np
from scipy import sparse

from lode import candidates
from lode.candidates import Candidates, _Index, keep_share, union
from lode.dataset import Dataset
from lode.rankers import Signals

DAY = 86400
WINDOW = 3 * DAY


def world(origin: int = 0) -> Dataset:
    """People 0 and 1 view, 2 to 5 write. Viewer 0 follows author 2 and liked an old item of author 3, as did
    viewer 1, who then liked item 4. Item 5 is fresh, item 6 is viewer 0's own, viewer 0 already liked item 7."""
    days = np.array([9, 1, 9, 2, 9, 9.9, 9, 8])
    ds = Dataset(
        n_people=6,
        item_author=np.array([2, 2, 3, 3, 4, 5, 0, 4], np.int32),
        item_created=(origin + days * DAY).astype(np.int64),
        eng_user=np.array([0, 1, 1, 0], np.int32),
        eng_item=np.array([3, 3, 4, 7], np.int32),
        eng_ts=(origin + np.array([2.5, 2.5, 9.5, 8.5]) * DAY).astype(np.int64),
        follows=sparse.csr_matrix((np.ones(1, dtype=bool), ([0], [2])), shape=(6, 6)),
    )
    # Item 2 reads like item 3, which both viewers liked; item 5 reads like nothing they liked.
    e1, e2, e3 = np.eye(384, dtype=np.float32)[:3]
    ds.vector_index = np.array([-1, -1, 1, 2, -1, 0, -1, -1], np.int32)
    ds.vectors = np.array([e3, (0.9 * e1 + 0.1 * e2) / np.linalg.norm([0.9, 0.1]), e1], dtype=np.float16)
    ds.item_ids = np.repeat(np.arange(100, 108, dtype=np.uint8)[:, None], 32, axis=1)
    return ds


def sources_for(user, muted=np.empty(0, np.int64), float32_after=None):
    ds = world()
    preselect = Candidates(Signals(ds, train_end=5 * DAY), WINDOW, float32_after)
    found = preselect.for_user(user, 10 * DAY, np.random.default_rng(0), muted)
    return {name: sorted(items.tolist()) for name, items in found.items()}


def test_each_source_finds_its_own_items():
    found = sources_for(0)
    assert found["follows"] == [0]
    assert found["affinity"] == [2]
    assert found["co-engagement"] == [4]
    assert found["trending"] == [4]
    assert found["fresh"] == found["explore"] == [0, 2, 4, 5]


def test_own_items_engaged_items_and_muted_authors_are_left_out():
    found = sources_for(0, muted=np.array([2]))
    assert found["follows"] == []
    assert all(0 not in items and 6 not in items and 7 not in items for items in found.values())


def test_someone_unknown_gets_what_needs_no_profile():
    found = sources_for(None)
    assert set(found) == {"trending", "fresh", "explore"}
    assert found["fresh"] == [0, 2, 4, 5, 6, 7]


def test_content_prefers_texts_like_what_the_user_liked(monkeypatch):
    monkeypatch.setattr(candidates, "CONTENT", 1)
    assert sources_for(0)["content"] == [2]
    assert sources_for(0, float32_after=0)["content"] == [2]


def test_index_returns_the_latest_values_of_each_key_in_the_range():
    index = _Index(np.array([1, 1, 1, 2, 2]), np.array([10, 20, 30, 15, 40]), np.array([0, 1, 2, 3, 4]))
    values, owner = index.between(np.array([2, 1]), 12, 35, last=1)
    assert values.tolist() == [3, 2]
    assert owner.tolist() == [0, 1]


def test_union_merges_sources():
    assert union({"a": np.array([3, 1]), "b": np.array([1, 2])}).tolist() == [1, 2, 3]


def with_languages(ds: Dataset) -> Dataset:
    # Item 0 is French, 2 and 3 German, 5 has no text, the rest English.
    ds.languages = ["de", "en", "fr", "und"]
    ds.item_lang = np.array([2, 1, 0, 0, 1, 3, 1, 1], np.int16)
    return ds


def test_the_device_language_decides_for_a_newcomer_and_nudges_anyone_else():
    signals = Signals(with_languages(world()), train_end=5 * DAY)
    french = np.array([2])
    assert signals.language_share(None, french).tolist() == [0, 0, 1, 0]
    assert signals.read_languages(signals.language_share(None, french)).tolist() == [2]
    # Viewer 0 engaged once with German before train_end: one German engagement against five for the device.
    assert np.allclose(signals.language_share(0, french), [1 / 6, 0, 5 / 6, 0])
    assert signals.read_languages(signals.language_share(None)) is None


def test_sources_that_know_nothing_of_the_user_keep_to_their_languages():
    ds = with_languages(world())
    preselect = Candidates(Signals(ds, train_end=5 * DAY), WINDOW)
    found = preselect.for_user(None, 10 * DAY, np.random.default_rng(0), languages=np.array([2]))
    assert sorted(found["fresh"].tolist()) == [0, 5]


def test_items_without_text_cannot_crowd_out_the_viewers_language(monkeypatch):
    monkeypatch.setattr(candidates, "FRESH", 3)
    # Items 0 and 1 are French, items 2 to 11 have no text and are newer.
    ds = Dataset(
        n_people=2,
        item_author=np.ones(12, np.int32),
        item_created=(np.arange(12) * 3600 + 9 * DAY).astype(np.int64),
        eng_user=np.array([0], np.int32),
        eng_item=np.array([0], np.int32),
        eng_ts=np.array([9 * DAY + 60], np.int64),
        follows=sparse.csr_matrix((2, 2), dtype=bool),
    )
    ds.languages, ds.item_lang = ["fr", "und"], np.array([0, 0] + [1] * 10, np.int16)
    preselect = Candidates(Signals(ds, train_end=DAY), WINDOW)
    found = preselect.for_user(None, 10 * DAY, np.random.default_rng(0), languages=np.array([0]))
    assert sorted(found["fresh"].tolist()) == [0, 1, 11]


def test_sensitive_content_waits_until_the_viewer_engaged_with_some():
    ds = world()
    ds.item_sensitive = np.zeros(8, bool)
    ds.item_sensitive[[0, 3]] = True
    signals = Signals(ds, train_end=5 * DAY)
    # Viewer 0 liked item 3, which is sensitive; nobody unknown has.
    assert signals.shows_sensitive(0) and not signals.shows_sensitive(None)
    preselect = Candidates(signals, WINDOW)
    hidden = preselect.for_user(0, 10 * DAY, np.random.default_rng(0), sensitive=False)
    shown = preselect.for_user(0, 10 * DAY, np.random.default_rng(0), sensitive=True)
    assert hidden["follows"].tolist() == [] and shown["follows"].tolist() == [0]


def test_machine_payloads_are_never_offered():
    ds = world()
    ds.item_payload = np.zeros(8, bool)
    ds.item_payload[[0, 3, 5]] = True
    preselect = Candidates(Signals(ds, train_end=5 * DAY), WINDOW)
    for user in (0, None):
        found = preselect.for_user(user, 10 * DAY, np.random.default_rng(0))
        assert all(not ds.item_payload[items].any() for items in found.values())
    assert sorted(preselect.for_user(None, 10 * DAY, np.random.default_rng(0))["fresh"].tolist()) == [2, 4, 6, 7]


def test_items_without_text_are_pictures_and_videos():
    ds = with_languages(world())
    # Item 5 has no language; item 4, in English, has a picture too.
    ds.item_media = np.zeros(8, bool)
    ds.item_media[4] = True
    preselect = Candidates(Signals(ds, train_end=5 * DAY), WINDOW)
    found = preselect.for_user(None, 10 * DAY, np.random.default_rng(0), languages=np.array([2]))
    assert sorted(found["fresh"].tolist()) == [0]
    ds.item_media[5] = True
    found = preselect.for_user(None, 10 * DAY, np.random.default_rng(0), languages=np.array([2]))
    assert sorted(found["fresh"].tolist()) == [0, 5]


def test_a_share_of_preferred_items_moves_ahead_in_order():
    order = np.array([10, 11, 12, 13, 14, 15])
    preferred = np.array([False, False, False, True, False, True])
    assert keep_share(order, preferred, 0.5, 4).tolist() == [10, 13, 11, 15]
    assert keep_share(order, preferred, 0, 6).tolist() == order.tolist()


def test_a_share_never_holds_back_better_items_nor_waits_for_missing_ones():
    order = np.array([10, 11, 12, 13])
    assert keep_share(order, np.array([True, True, True, False]), 0.5, 4).tolist() == order.tolist()
    assert keep_share(order, np.array([False, True, False, False]), 1, 4).tolist() == [11, 10, 12, 13]
