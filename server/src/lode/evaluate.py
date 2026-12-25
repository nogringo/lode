import logging
from dataclasses import dataclass

import numpy as np
import pandas as pd

from . import learned
from .candidates import SOURCES, WITHOUT_TEXT_SHARE, Candidates, keep_share, union
from .dataset import Dataset
from .rankers import Scores, Signals, baselines

log = logging.getLogger(__name__)

DAY = 86400
NEW_USER_ENGAGEMENTS = 5
LEARNED_BATCH_ROWS = 1_000_000
# Newcomers' trees also learn from this share of people described without any language, for devices that give none.
WITHOUT_LANGUAGE_SHARE = 1 / 4



@dataclass(frozen=True)
class Pool:
    description: str
    engaged_only: bool
    # Each negative is scored when it was as old as the positive, so freshness tells them apart no more.
    same_age: bool


POOLS = {
    "river": Pool("everything published in the window", False, False),
    "engaged": Pool("items that someone else engaged with", True, False),
    "river, same age": Pool("everything published, each scored at the age the engaged item had", False, True),
    "engaged, same age": Pool("items someone else engaged with, each scored at the age the engaged item had", True, True),
}


@dataclass(frozen=True)
class Settings:
    test_days: float = 7
    window_days: float = 3
    negatives: int = 999
    cases: int = 20_000
    per_user: int = 20
    seed: int = 0
    fit_days: float = 7
    fit_cases: int = 20_000
    fit_negatives: int = 100


@dataclass
class Result:
    ranks: pd.DataFrame
    cases: pd.DataFrame
    test_start: int


def evaluate(ds: Dataset, settings: Settings) -> Result:
    """Replays the last `test_days`: each engagement on fresh content becomes a case, where the
    engaged item is hidden among `negatives` items published in the same window, drawn from each
    pool, and every ranker scores them with only what was known before the engagement."""
    rng = np.random.default_rng(settings.seed)
    end = int(ds.eng_ts.max()) + 1
    test_start = end - 1 - int(settings.test_days * DAY)
    window = int(settings.window_days * DAY)
    signals = Signals(ds, test_start)
    rankers = baselines(signals, rng)
    eligible = eligible_items(ds)
    cases = make_cases(ds, test_start, end, window, settings.cases, settings.per_user, rng, eligible)
    samplers = _samplers(ds, eligible, window, engaged_by_user(ds, cases["user"].unique()), rng)
    models = train(ds, test_start, settings, eligible) if settings.fit_cases else {}
    features = learned.Features(signals)
    log.info("%d cases from %d users", len(cases), cases["user"].nunique())

    rows, batch = [], _LearnedBatch(models)
    for done, (user, group) in enumerate(cases.groupby("user", sort=False)):
        scorers = [(r.name, r.for_user(user)) for r in rankers]
        describe = features.for_user(user) if models else None
        for case in group.itertuples():
            for pool, sampler in samplers.items():
                drawn = sampler.sample(user, case.item, case.t, settings.negatives)
                if drawn is None:
                    continue
                candidates = np.concatenate([[case.item], drawn[0]])
                times = np.concatenate([[case.t], drawn[1]])
                for name, scorer in scorers:
                    rows.append((case.Index, pool, name, _rank(scorer(candidates, times), rng)))
                if describe:
                    batch.add((case.Index, pool), describe(candidates, times))
                    if batch.rows >= LEARNED_BATCH_ROWS:
                        rows += batch.rank(rng)
        if done and done % 500 == 0:
            log.info("%d users scored", done)
    rows += batch.rank(rng)

    _describe_segments(cases, ds, signals)
    ranks = pd.DataFrame(rows, columns=["case", "pool", "ranker", "rank"])
    return Result(ranks, cases, test_start)


def train(ds: Dataset, end: int, settings: Settings, eligible: np.ndarray, newcomers: bool = False) -> dict:
    """Trains the learned rankers on the `fit_days` before `end`, with profiles frozen where those start, as
    the test freezes them at its own start. Each training engagement sits beside negatives from every pool.
    With `newcomers`, each user is described as if they had just arrived, known by their main language at most:
    trees that never met an empty profile rank one almost at random."""
    rng = np.random.default_rng(settings.seed + 1)
    fit_start = end - int(settings.fit_days * DAY)
    window = int(settings.window_days * DAY)
    cases = make_cases(ds, fit_start, end, window, settings.fit_cases, settings.per_user, rng, eligible)
    if not len(cases):
        return {}
    samplers = _samplers(ds, eligible, window, engaged_by_user(ds, cases["user"].unique()), rng)
    signals = Signals(ds, fit_start)
    features = learned.Features(signals)

    def as_newcomer(user: int):
        unknown = rng.random() < WITHOUT_LANGUAGE_SHARE
        return features.for_user(None, np.empty(0, np.int64) if unknown else _main_language(signals, user))

    describe = as_newcomer if newcomers else features.for_user
    x, y = learned.training_set(describe, cases, samplers, settings.fit_negatives)
    who = "newcomers" if newcomers else "users"
    log.info("training on %d cases from %d %s, %d rows", y.sum(), cases["user"].nunique(), who, len(y))
    return learned.fit(x, y, settings.seed)


RETRIEVAL_HIT_AT = [10, 50]
# Each case is also served as if its user had just arrived: knowing nothing, then knowing only their language.
NEWCOMERS = ["newcomer", "newcomer + language"]


def evaluate_retrieval(ds: Dataset, settings: Settings) -> pd.DataFrame:
    """Replays the last `test_days` as the feed server would serve them: for each engagement, which candidate
    sources would have preselected the engaged item, and where the trees rank it among all the candidates.
    Each case is served again to a newcomer with no history, then to one whose device language is the main
    language of the user's past engagements."""
    rng = np.random.default_rng(settings.seed)
    end = int(ds.eng_ts.max()) + 1
    test_start = end - 1 - int(settings.test_days * DAY)
    window = int(settings.window_days * DAY)
    signals = Signals(ds, test_start)
    eligible = eligible_items(ds)
    cases = make_cases(ds, test_start, end, window, settings.cases, settings.per_user, rng, eligible)
    model = train(ds, test_start, settings, eligible)["trees"]
    newcomer_model = train(ds, test_start, settings, eligible, newcomers=True)["trees"]
    candidates, features = Candidates(signals, window), learned.Features(signals)
    log.info("%d cases from %d users", len(cases), cases["user"].nunique())

    found, sizes, rows = [], [], []
    batches = {name: _LearnedBatch({"trees": newcomer_model if name else model}) for name in ["", *NEWCOMERS]}
    retrieved = {name: [] for name in NEWCOMERS}
    for done, (user, group) in enumerate(cases.groupby("user", sort=False)):
        none = np.empty(0, np.int64)
        views = {"": (user, none), "newcomer": (None, none), "newcomer + language": (None, _main_language(signals, user))}
        served = {
            name: (
                viewer,
                signals.read_languages(signals.language_share(viewer, device)),
                signals.shows_sensitive(viewer),
                features.for_user(viewer, device),
            )
            for name, (viewer, device) in views.items()
        }
        for case in group.itertuples():
            for name, (viewer, read, sensitive, describe) in served.items():
                sources = candidates.for_user(viewer, case.t, rng, languages=read, sensitive=sensitive)
                pool = union(sources)
                if name:
                    retrieved[name].append(case.item in pool)
                else:
                    found.append([case.Index] + [case.item in sources.get(source, ()) for source in SOURCES])
                    sizes.append(len(pool))
                if case.item in pool:
                    ordered = np.concatenate([[case.item], pool[pool != case.item]])
                    readable = np.isin(ds.item_lang[ordered], read) if name and read is not None else None
                    batch = batches[name]
                    batch.add((case.Index, name), describe(ordered, np.full(len(ordered), case.t)), readable)
                    if batch.rows >= LEARNED_BATCH_ROWS:
                        rows += batch.rank(rng)
        if done and done % 500 == 0:
            log.info("%d users served", done)
    for batch in batches.values():
        rows += batch.rank(rng)
    log.info("%.0f candidates per request on average, %.0f at most", np.mean(sizes), np.max(sizes))

    _describe_segments(cases, ds, signals)
    found = pd.DataFrame(found, columns=["case", *SOURCES]).set_index("case")
    cases = cases.join(found)
    cases["any source"] = cases[SOURCES].any(axis=1)
    ranks = pd.DataFrame(rows, columns=["case", "view", "ranker", "rank"]).set_index(["case", "view"])["rank"]
    for name in ["", *NEWCOMERS]:
        prefix = f"{name}: " if name else ""
        if name:
            cases[f"{prefix}any source"] = retrieved[name]
        view_ranks = ranks.xs(name, level="view") if name in ranks.index.get_level_values("view") else pd.Series(dtype=float)
        for k in RETRIEVAL_HIT_AT:
            cases[f"{prefix}trees top {k}"] = cases.index.map(view_ranks).fillna(np.inf).to_numpy() <= k
    return cases


def _main_language(signals: Signals, user: int) -> np.ndarray:
    """The code of the language the user engaged with most, leaving undetermined items aside, if any."""
    share = signals.language_share(user)
    if share is None:
        return np.empty(0, np.int64)
    share = share.copy()
    if signals.undetermined >= 0:
        share[signals.undetermined] = 0
    return np.array([share.argmax()]) if share.any() else np.empty(0, np.int64)


def retrieval_summary(cases: pd.DataFrame) -> tuple[list[str], list[tuple]]:
    """Share of engaged items each source preselects, and the trees' hit rates among all candidates, per segment."""
    measures = [
        *SOURCES,
        *(f"{prefix}{m}" for prefix in ["", *(f"{n}: " for n in NEWCOMERS)] for m in ["any source", *(f"trees top {k}" for k in RETRIEVAL_HIT_AT)])
    ]
    headers, rows = ["measure"], {m: [m] for m in measures}
    for segment, select in SEGMENTS.items():
        part = cases[select(cases)]
        headers.append(f"{segment} ({len(part):,})")
        for m in measures:
            rows[m].append(f"{100 * part[m].mean():.1f}%")
    return headers, [tuple(r) for r in rows.values()]


def eligible_items(ds: Dataset) -> np.ndarray:
    # With vectors, every ranker sees only items that have one, so the content ranker is not judged on gaps.
    return ds.vector_index >= 0 if ds.vectors is not None else np.ones(ds.n_items, dtype=bool)


def _samplers(
    ds: Dataset, eligible: np.ndarray, window: int, engaged: dict[int, np.ndarray], rng: np.random.Generator
) -> dict[str, "NegativeSampler"]:
    everything, engaged_items = np.flatnonzero(eligible), np.unique(ds.eng_item)
    engaged_items = engaged_items[eligible[engaged_items]]
    return {
        name: NegativeSampler(
            ds.item_created, engaged_items if pool.engaged_only else everything, window, engaged, rng, pool.same_age
        )
        for name, pool in POOLS.items()
    }


def _describe_segments(cases: pd.DataFrame, ds: Dataset, signals: Signals) -> None:
    users, items = cases["user"].to_numpy(), cases["item"].to_numpy()
    authors = ds.item_author[items]
    cases["followed"] = [_followed(ds, u, a) for u, a in zip(users, authors)]
    cases["new_user"] = signals.train_engagements[users] < NEW_USER_ENGAGEMENTS
    cases["new_author"] = np.asarray(signals.affinity[users, authors]).ravel() == 0
    cases["first"] = signals.history.count_before(items, cases["t"].to_numpy()) == 0


def make_cases(
    ds: Dataset,
    start: int,
    end: int,
    window: int,
    count: int,
    per_user: int,
    rng: np.random.Generator,
    eligible: np.ndarray,
) -> pd.DataFrame:
    """Engagements between start and end on items published in the window before them, at most `per_user` each."""
    chosen = (ds.eng_ts >= start) & (ds.eng_ts < end)
    users, items, ts = ds.eng_user[chosen], ds.eng_item[chosen], ds.eng_ts[chosen]
    created = ds.item_created[items]
    fresh = (created < ts) & (created >= ts - window) & eligible[items]
    cases = pd.DataFrame({"user": users[fresh], "item": items[fresh], "t": ts[fresh]})
    cases = cases.sample(frac=1, random_state=rng)
    cases = cases[cases.groupby("user").cumcount() < per_user]
    return cases.iloc[:count].reset_index(drop=True)


def engaged_by_user(ds: Dataset, users: np.ndarray) -> dict[int, np.ndarray]:
    wanted = np.isin(ds.eng_user, users)
    return {user: np.asarray(items) for user, items in pd.Series(ds.eng_item[wanted]).groupby(ds.eng_user[wanted])}


class NegativeSampler:
    """Draws items of a pool that the user never engaged with, published in the window before t, or with
    `same_age`, in the window before the positive was, each to be scored once it was as old as the positive."""

    def __init__(
        self,
        item_created: np.ndarray,
        pool: np.ndarray,
        window: int,
        engaged: dict[int, np.ndarray],
        rng: np.random.Generator,
        same_age: bool = False,
    ):
        self._item_created = item_created
        self._order = pool[np.argsort(item_created[pool], kind="stable")]
        self._created = item_created[self._order]
        self._window = window
        self._engaged = engaged
        self._rng = rng
        self._same_age = same_age

    def sample(self, user: int, positive: int, t: int, k: int) -> tuple[np.ndarray, np.ndarray] | None:
        """Returns the negatives and the time to score each one at, or None when the window is too thin."""
        anchor = self._item_created[positive] if self._same_age else t
        lo = np.searchsorted(self._created, anchor - self._window)
        hi = np.searchsorted(self._created, anchor)
        excluded = np.append(self._engaged.get(user, np.empty(0, np.int64)), positive)
        if hi - lo < 2 * (k + len(excluded)):
            return None
        chosen = np.empty(0, dtype=np.int64)
        while len(chosen) < k:
            draw = self._order[self._rng.integers(lo, hi, size=2 * k)]
            chosen = np.union1d(chosen, draw[~np.isin(draw, excluded)])
        negatives = self._rng.choice(chosen, k, replace=False)
        times = t - anchor + self._item_created[negatives] if self._same_age else np.full(k, t)
        return negatives, times


class _LearnedBatch:
    """Candidates waiting for the learned models: trees cost little per row, but a lot per call."""

    def __init__(self, models: dict):
        self.models = models
        self.keys, self.blocks, self.readable, self.rows = [], [], [], 0

    def add(self, key: tuple, block: np.ndarray, readable: np.ndarray | None = None) -> None:
        """`readable` flags the candidates in the languages of a newcomer, who gets a share of them."""
        self.keys.append(key)
        self.blocks.append(block)
        self.readable.append(readable)
        self.rows += len(block)

    def rank(self, rng: np.random.Generator) -> list[tuple]:
        if not self.blocks:
            return []
        x = np.concatenate(self.blocks)
        bounds = np.cumsum([len(b) for b in self.blocks])[:-1]
        ranked = []
        for name, model in self.models.items():
            split = np.split(model.decision_function(x), bounds)
            for (case, pool), scores, readable in zip(self.keys, split, self.readable):
                rank = _rank(scores, rng) if readable is None else _rank_for_newcomer(scores, readable, rng)
                ranked.append((case, pool, f"learned ({name})", rank))
        self.keys, self.blocks, self.readable, self.rows = [], [], [], 0
        return ranked


def _rank(scores: Scores, rng: np.random.Generator) -> int:
    """Rank of the first candidate, breaking exact ties at random."""
    primary, secondary = scores if isinstance(scores, tuple) else (scores, None)
    better = primary[1:] > primary[0]
    tied = primary[1:] == primary[0]
    if secondary is not None:
        better |= tied & (secondary[1:] > secondary[0])
        tied &= secondary[1:] == secondary[0]
    return 1 + int(better.sum()) + int(rng.integers(0, tied.sum() + 1))


def _rank_for_newcomer(scores: np.ndarray, readable: np.ndarray, rng: np.random.Generator) -> float:
    """Rank of the first candidate once the newcomer's languages got their share, infinite past the last rank read."""
    order = np.lexsort((rng.random(len(scores)), -scores))
    served = keep_share(order, readable[order], 1 - WITHOUT_TEXT_SHARE, max(RETRIEVAL_HIT_AT))
    position = np.flatnonzero(served == 0)
    return 1 + position[0] if len(position) else np.inf


def _followed(ds: Dataset, user: int, author: int) -> bool | None:
    followed = ds.followed_by(user)
    return None if len(followed) == 0 else bool((followed == author).any())


SEGMENTS = {
    "all": lambda c: np.ones(len(c), dtype=bool),
    "followed author": lambda c: c["followed"].eq(True).to_numpy(),
    "unfollowed author": lambda c: c["followed"].eq(False).to_numpy(),
    "new author": lambda c: c["new_author"].to_numpy(),
    "new users": lambda c: c["new_user"].to_numpy(),
    "first engagement": lambda c: c["first"].to_numpy(),
}


def summary(result: Result, pool: str, hit_at: int) -> tuple[list[str], list[tuple], list[tuple]]:
    """Returns headers, then hit-rate rows and mean-reciprocal-rank rows, one per ranker."""
    rankers = list(pd.unique(result.ranks["ranker"]))
    ranks = result.ranks[result.ranks["pool"] == pool].merge(result.cases, left_on="case", right_index=True)
    headers, hits, mrr = ["ranker"], {r: [r] for r in rankers}, {r: [r] for r in rankers}
    for segment, select in SEGMENTS.items():
        part = ranks[select(ranks)]
        headers.append(f"{segment} ({part['case'].nunique():,})")
        by_ranker = part.groupby("ranker")["rank"]
        hit_rate = by_ranker.apply(lambda r: (r <= hit_at).mean())
        reciprocal = by_ranker.apply(lambda r: (1 / r).mean())
        for r in rankers:
            hits[r].append(f"{100 * hit_rate.get(r, float('nan')):.1f}%")
            mrr[r].append(f"{reciprocal.get(r, float('nan')):.3f}")
    return headers, [tuple(v) for v in hits.values()], [tuple(v) for v in mrr.values()]
