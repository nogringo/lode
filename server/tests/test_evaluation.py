import numpy as np
import pandas as pd
from scipy import sparse

from lode.dataset import Dataset, assemble
from lode.evaluate import NegativeSampler, _rank
from lode.rankers import History, Signals, baselines, positions


def dataset(item_author, item_created, engagements, n_people=6):
    users, items, ts = zip(*engagements)
    return Dataset(
        n_people=n_people,
        item_author=np.array(item_author, np.int32),
        item_created=np.array(item_created, np.int64),
        eng_user=np.array(users, np.int32),
        eng_item=np.array(items, np.int32),
        eng_ts=np.array(ts, np.int64),
        follows=sparse.csr_matrix((n_people, n_people), dtype=bool),
    )


def test_assemble_keeps_the_first_engagement_and_drops_engagements_on_own_items():
    items = pd.DataFrame({"author": [1], "created": [100]})
    engagements = pd.DataFrame({"user": [2, 2, 1], "item": [0, 0, 0], "ts": [200, 150, 300]})
    follows = pd.DataFrame({"follower": [2, 2], "followed": [1, 1]})
    ds = assemble(3, items, engagements, follows)
    assert ds.eng_ts.tolist() == [150]
    assert ds.followed_by(2).tolist() == [1]
    assert ds.followed_by(1).tolist() == []


def test_history_only_sees_the_past():
    ds = dataset([0, 1], [0, 0], [(2, 0, 10), (3, 0, 20), (2, 1, 15)])
    history = History(ds)
    assert history.count_before(np.array([0, 1, 0]), 16).tolist() == [1, 1, 1]
    assert history.count_before(np.array([0]), 20).tolist() == [1]
    users, owner = history.engagers_before(np.array([1, 0]), 21)
    assert users.tolist() == [2, 2, 3]
    assert owner.tolist() == [0, 1, 1]


def test_rank_counts_better_candidates():
    rng = np.random.default_rng(0)
    assert _rank(np.array([5.0, 1, 2, 9]), rng) == 2


def test_rank_uses_the_tie_break_score():
    rng = np.random.default_rng(0)
    assert _rank((np.array([1.0, 1, 0]), np.array([0.5, 0.9, 1])), rng) == 2


def test_rank_spreads_exact_ties_at_random():
    rng = np.random.default_rng(0)
    ranks = {_rank(np.zeros(4), rng) for _ in range(200)}
    assert ranks == {1, 2, 3, 4}


def test_negatives_come_from_the_window_and_skip_what_the_user_engaged_with():
    n = 5000
    created = np.arange(n, dtype=np.int64)
    engagements = [(0, 4000 + i, 9000) for i in range(50)]
    ds = dataset(np.zeros(n), created, engagements)
    rng = np.random.default_rng(0)
    engaged = {0: np.arange(4000, 4050)}
    sampler = NegativeSampler(ds.item_created, np.arange(n), window=2000, engaged=engaged, rng=rng)
    negatives, times = sampler.sample(user=0, positive=4999, t=5000, k=300)
    assert len(set(negatives.tolist())) == 300
    assert (times == 5000).all()
    assert created[negatives].min() >= 3000
    assert not set(negatives.tolist()) & (set(range(4000, 4050)) | {4999})


def test_co_engagement_follows_similar_people():
    # 0 and 1 liked the same author's item; 2 liked another. Then 1 and 2 each liked a new item.
    ds = dataset(
        item_author=[3, 4, 5, 5],
        item_created=[0, 0, 90, 90],
        engagements=[(0, 0, 10), (1, 0, 10), (2, 1, 10), (1, 2, 100), (2, 3, 100)],
    )
    signals = Signals(ds, train_end=50)
    co_engagement = next(r for r in baselines(signals, np.random.default_rng(0)) if r.name == "co-engagement")
    primary, _ = co_engagement.for_user(0)(np.array([2, 3]), 200)
    assert primary[0] > primary[1]


def test_negatives_only_come_from_the_pool():
    n = 5000
    ds = dataset(np.zeros(n), np.arange(n, dtype=np.int64), [(1, 0, 0)])
    pool = np.arange(0, n, 2)
    sampler = NegativeSampler(ds.item_created, pool, window=4000, engaged={}, rng=np.random.default_rng(0))
    negatives, _ = sampler.sample(user=0, positive=4999, t=5000, k=300)
    assert (negatives % 2 == 0).all()


def test_same_age_negatives_are_scored_as_old_as_the_positive():
    n = 5000
    created = np.arange(n, dtype=np.int64) * 10
    ds = dataset(np.zeros(n), created, [(1, 0, 0)])
    sampler = NegativeSampler(ds.item_created, np.arange(n), window=20000, engaged={}, rng=np.random.default_rng(0), same_age=True)
    negatives, times = sampler.sample(user=0, positive=4000, t=40_600, k=300)
    assert (created[negatives] < created[4000]).all()
    assert (times - created[negatives] == 600).all()


def test_positions_follow_the_primary_then_the_tie_break_score():
    rng = np.random.default_rng(0)
    scores = (np.array([1.0, 2, 1, 0]), np.array([0.1, 0, 0.5, 9]))
    assert positions(scores, rng).tolist() == [2, 0, 1, 3]


def test_content_ranks_items_like_what_the_user_engaged_with():
    # User 0 liked item 0 before the test. Item 2 resembles it, item 3 does not, item 4 has no vector.
    ds = dataset(
        item_author=[3, 4, 5, 5, 5],
        item_created=[0, 0, 90, 90, 90],
        engagements=[(0, 0, 10), (1, 1, 10)],
    )
    ds.vector_index = np.array([0, 1, 2, 3, -1], dtype=np.int32)
    ds.vectors = np.array([[1, 0, 0, 0], [0, 1, 0, 0], [0.9, 0.1, 0, 0], [0, 0, 1, 0]], dtype=np.float16)
    ds.vectors = np.pad(ds.vectors, ((0, 0), (0, 380)))
    signals = Signals(ds, train_end=50)
    content = next(r for r in baselines(signals, np.random.default_rng(0)) if r.name == "content")
    similarity, _ = content.for_user(0)(np.array([2, 3, 4]), 200)
    assert similarity[0] > similarity[1] > similarity[2]


def test_read_vector_copy_parses_postgres_binary_rows_across_blocks():
    from pgvector import HalfVector

    from lode.dataset import read_vector_copy

    rng = np.random.default_rng(0)
    expected = rng.standard_normal((3, 384)).astype(np.float16)
    stream = b"PGCOPY\n\xff\r\n\x00" + (0).to_bytes(4, "big") + (0).to_bytes(4, "big")
    for item, vector in zip([7, 2, 5], expected):
        payload = HalfVector(vector).to_binary()
        stream += (2).to_bytes(2, "big") + (8).to_bytes(4, "big") + item.to_bytes(8, "big")
        stream += len(payload).to_bytes(4, "big") + payload
    stream += b"\xff\xff"
    blocks = [stream[i : i + 333] for i in range(0, len(stream), 333)]

    index, vectors = read_vector_copy(blocks, n_items=10, count=3)

    assert index.tolist() == [-1, -1, 1, -1, -1, 2, -1, 0, -1, -1]
    assert np.array_equal(vectors, expected)


def test_features_describe_each_candidate_for_the_user():
    from lode.learned import FEATURES, Features

    # User 0 liked an item of author 3 and follows 1 and author 5; user 1 liked the same item, then item 2.
    ds = dataset(
        item_author=[3, 4, 5, 5],
        item_created=[0, 0, 90, 90],
        engagements=[(0, 0, 10), (1, 0, 10), (1, 2, 100)],
    )
    ds.follows = sparse.csr_matrix((np.ones(2, dtype=bool), ([0, 0], [1, 5])), shape=(6, 6))
    x = Features(Signals(ds, train_end=50)).for_user(0)(np.array([2, 3, 0]), 200)
    column = {name: x[:, i].tolist() for i, name in enumerate(FEATURES)}
    log2 = float(np.log1p(np.float32(1)))
    assert column["affinity"] == [0, 0, log2]
    assert column["affinity share"] == [0, 0, 1]
    assert column["follows"] == [1, 1, 0]
    assert column["followed engagers"] == [log2, 0, log2]
    assert column["co-engagement"] == [log2, 0, log2]
    assert column["engagements"] == [log2, 0, float(np.log1p(np.float32(2)))]


def test_learned_rankers_pick_up_a_favorite_author():
    from lode.evaluate import Settings, evaluate

    # People 0 to 9 are authors; each of the 20 users 10 to 29 only engages with one of them.
    rng = np.random.default_rng(0)
    day = 86400
    item_author = rng.integers(0, 10, 4000)
    item_created = np.sort(rng.integers(0, 30 * day, 4000))
    engagements = []
    for user in range(10, 30):
        for t in rng.integers(4 * day, 30 * day, 60):
            fresh = np.flatnonzero((item_author == user % 10) & (item_created < t) & (item_created >= t - 3 * day))
            if len(fresh):
                engagements.append((user, rng.choice(fresh), t))
    ds = dataset(item_author, item_created, engagements, n_people=30)
    settings = Settings(negatives=19, cases=300, fit_cases=300, fit_negatives=20)

    ranks = evaluate(ds, settings).ranks
    river = ranks[ranks["pool"] == "river"]
    hit_at_3 = river.groupby("ranker")["rank"].apply(lambda r: (r <= 3).mean())
    assert hit_at_3["learned (linear)"] > 0.6
    assert hit_at_3["learned (trees)"] > 0.6
    assert hit_at_3["random"] < 0.3


def test_retrieval_replays_each_case_for_the_user_and_for_newcomers():
    from lode.evaluate import Settings, evaluate_retrieval, retrieval_summary

    # Each of the 20 users reads one of two languages and engages with one author who writes in it.
    rng = np.random.default_rng(0)
    day = 86400
    item_author = rng.integers(0, 10, 4000)
    item_created = np.sort(rng.integers(0, 30 * day, 4000))
    engagements = []
    for user in range(10, 30):
        for t in rng.integers(4 * day, 30 * day, 60):
            fresh = np.flatnonzero((item_author == user % 10) & (item_created < t) & (item_created >= t - 3 * day))
            if len(fresh):
                engagements.append((user, rng.choice(fresh), t))
    ds = dataset(item_author, item_created, engagements, n_people=30)
    ds.languages = ["en", "fr", "und"]
    ds.item_lang = (item_author % 2).astype(np.int16)

    cases = evaluate_retrieval(ds, Settings(cases=100, fit_cases=200, fit_negatives=20))
    headers, rows = retrieval_summary(cases)
    measures = {row[0]: float(row[1].rstrip("%")) for row in rows}
    assert measures["any source"] > 90
    assert measures["newcomer + language: trees top 50"] >= measures["newcomer: trees top 50"]
