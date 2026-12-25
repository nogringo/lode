import logging
from collections.abc import Callable

import numpy as np
import pandas as pd
from sklearn.ensemble import HistGradientBoostingClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

from .rankers import Signals

log = logging.getLogger(__name__)

FEATURES = [
    "affinity",
    "affinity share",
    "follows",
    "followed engagers",
    "co-engagement",
    "content",
    "language",
    "engagements",
    "trending",
    "age",
    "author mean",
    "author followers",
    "author age",
    "domain mean",
    "lookalike",
    "user engagements",
]


class Features:
    """What a learned ranker knows about each candidate, for one user at time t."""

    def __init__(self, signals: Signals):
        self.signals = signals
        ds = signals.ds
        self._author_followers = np.log1p(np.bincount(ds.follows.indices, minlength=ds.n_people))
        self._author_mean = np.log(signals.author_mean)
        self._domain_mean = None if signals.domain_mean is None else np.log(signals.domain_mean)

    def for_user(
        self, user: int | None, device: np.ndarray = np.empty(0, np.int64)
    ) -> Callable[[np.ndarray, np.ndarray], np.ndarray]:
        """`user` is None for someone the data has never seen; `device` holds the codes of the device's languages."""
        signals, ds = self.signals, self.signals.ds
        language_share = signals.language_share(user, device)
        if user is None:
            affinity, engagements, followed = np.zeros(ds.n_people), 0, np.empty(0, np.int32)
            similarity, taste = np.zeros(ds.n_people), None
        else:
            affinity = signals.affinity[user].toarray().ravel()
            engagements = signals.train_engagements[user]
            followed = ds.followed_by(user)
            similarity = signals.user_similarity(user)
            taste = signals.content_taste(user)

        def features(items: np.ndarray, t: np.ndarray) -> np.ndarray:
            n = len(items)
            authors = ds.item_author[items]
            engagers, owner = signals.history.engagers_before(items, t)
            counts = np.bincount(owner, minlength=n)
            age_hours = np.maximum(t - ds.item_created[items], 0) / 3600
            columns = {
                "affinity": np.log1p(affinity[authors]),
                "affinity share": affinity[authors] / max(engagements, 1),
                "follows": np.isin(authors, followed),
                "followed engagers": np.log1p(np.bincount(owner, np.isin(engagers, followed), minlength=n)),
                "co-engagement": np.log1p(np.bincount(owner, similarity[engagers], minlength=n)),
                "content": 0 if taste is None else np.maximum(signals.content_similarity(items, taste), 0),
                "language": 0 if language_share is None else language_share[ds.item_lang[items]],
                "engagements": np.log1p(counts),
                "trending": np.log1p(counts / (age_hours + 2) ** 1.5),
                "age": np.log1p(age_hours),
                "author mean": self._author_mean[authors],
                "author followers": self._author_followers[authors],
                "author age": np.log1p(np.maximum(t - signals.author_first_seen[authors], 0) / 3600),
                "domain mean": 0 if signals.domain_mean is None else self._domain_mean[signals.item_domain_group[items]],
                "lookalike": 0 if ds.item_lookalike is None else ds.item_lookalike[items],
                "user engagements": np.log1p(engagements),
            }
            x = np.empty((n, len(FEATURES)), dtype=np.float32)
            for i, name in enumerate(FEATURES):
                x[:, i] = columns[name]
            return x

        return features


def training_set(
    describe: Callable[[int], Callable], cases: pd.DataFrame, samplers: dict, negatives: int
) -> tuple[np.ndarray, np.ndarray]:
    """Each case gives its engaged item, labeled 1, and `negatives` items split across the pools, labeled 0.
    `describe` gives the features of candidates for a user, as `Features.for_user` does."""
    blocks, labels = [], []
    per_pool = negatives // len(samplers)
    for user, group in cases.groupby("user", sort=False):
        score = describe(user)
        for case in group.itertuples():
            drawn = [sampler.sample(user, case.item, case.t, per_pool) for sampler in samplers.values()]
            drawn = [d for d in drawn if d is not None]
            if not drawn:
                continue
            candidates = np.concatenate([[case.item], *(negatives for negatives, _ in drawn)])
            times = np.concatenate([[case.t], *(times for _, times in drawn)])
            blocks.append(score(candidates, times))
            labels.append(np.arange(len(candidates)) == 0)
    return np.concatenate(blocks), np.concatenate(labels)


def fit(x: np.ndarray, y: np.ndarray, seed: int) -> dict:
    """A linear model, readable through its weights, and boosted trees, which can learn interactions."""
    linear = make_pipeline(StandardScaler(), LogisticRegression(max_iter=1000))
    linear.fit(x, y)
    weights = ", ".join(f"{name} {w:+.2f}" for name, w in zip(FEATURES, linear[-1].coef_[0]))
    log.info("linear weights on standardized features: %s", weights)
    trees = HistGradientBoostingClassifier(max_iter=500, learning_rate=0.05, early_stopping=True, random_state=seed)
    trees.fit(x, y)
    log.info("trees: %d iterations", trees.n_iter_)
    return {"linear": linear, "trees": trees}

