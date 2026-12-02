from collections.abc import Callable
from dataclasses import dataclass

import numpy as np
from scipy import sparse

from .dataset import Dataset

# A scorer ranks candidate items for one user, each at its own time t. It returns scores, or (primary, tie-break) scores.
Scores = np.ndarray | tuple[np.ndarray, np.ndarray]
Scorer = Callable[[np.ndarray, np.ndarray], Scores]

# The device's languages count as this many engagements: decisive for a newcomer, a nudge for anyone else.
DEVICE_LANGUAGE_WEIGHT = 5
# A language that holds this share of someone's engagements is one they read.
READ_LANGUAGE_SHARE = 0.1


class History:
    """Engagements grouped by item, answering "what had happened to this item before t"."""

    def __init__(self, ds: Dataset):
        order = np.lexsort((ds.eng_ts, ds.eng_item))
        self.item = ds.eng_item[order]
        self.user = ds.eng_user[order]
        self._keys = (self.item.astype(np.int64) << 32) | ds.eng_ts[order]
        self._start = np.searchsorted(self.item, np.arange(ds.n_items))

    def count_before(self, items: np.ndarray, t: int) -> np.ndarray:
        return np.searchsorted(self._keys, (items.astype(np.int64) << 32) | t) - self._start[items]

    def engagers_before(self, items: np.ndarray, t: int) -> tuple[np.ndarray, np.ndarray]:
        """Returns the users who engaged before t, and for each one the position of its item in `items`."""
        counts = self.count_before(items, t)
        offsets = self._start[items] - (np.cumsum(counts) - counts)
        positions = np.repeat(offsets, counts) + np.arange(counts.sum())
        return self.user[positions], np.repeat(np.arange(len(items)), counts)


class Signals:
    """Everything a ranker may know: engagements as of t, and profiles learned before `train_end`."""

    def __init__(self, ds: Dataset, train_end: int):
        self.ds = ds
        self.history = History(ds)
        train = ds.eng_ts < train_end
        users, authors = ds.eng_user[train], ds.item_author[ds.eng_item[train]]
        shape = (ds.n_people, ds.n_people)
        self.affinity = sparse.csr_matrix((np.ones(len(users)), (users, authors)), shape=shape)
        self.affinity.sum_duplicates()
        self.train_engagements = np.bincount(users, minlength=ds.n_people)
        self.taste = _normalize_rows(self.affinity.log1p())
        self.author_mean = _shrunk_mean(ds.item_author, ds.n_people, ds, train_end)
        self.author_first_seen = np.full(ds.n_people, np.iinfo(np.int64).max)
        np.minimum.at(self.author_first_seen, ds.item_author, ds.item_created)
        sensitive = np.zeros(len(users), bool) if ds.item_sensitive is None else ds.item_sensitive[ds.eng_item[train]]
        self.sensitive_engagements = np.bincount(users[sensitive], minlength=ds.n_people)
        self.domain_mean = self.item_domain_group = None
        if ds.item_domain is not None:
            # Items without a link form one more group.
            self.item_domain_group = np.where(ds.item_domain < 0, len(ds.domains), ds.item_domain)
            self.domain_mean = _shrunk_mean(self.item_domain_group, len(ds.domains) + 1, ds, train_end)
        order = np.argsort(users, kind="stable")
        self._trained_users, self._trained_items = users[order], ds.eng_item[train][order]
        self.language_counts = None
        if ds.item_lang is not None:
            shape = (ds.n_people, len(ds.languages))
            languages = ds.item_lang[ds.eng_item[train]]
            self.language_counts = sparse.csr_matrix((np.ones(len(users)), (users, languages)), shape=shape)
            self.language_counts.sum_duplicates()
            self.undetermined = ds.languages.index("und") if "und" in ds.languages else -1

    def shows_sensitive(self, user: int | None) -> bool:
        """Content marked sensitive is kept from anyone who has not engaged with such content yet."""
        return user is not None and self.sensitive_engagements[user] > 0

    def language_share(self, user: int | None, device: np.ndarray = np.empty(0, np.int64)) -> np.ndarray | None:
        """Share of the user's engagements in each language, the device's languages counting as a few more."""
        if self.language_counts is None:
            return None
        share = np.zeros(len(self.ds.languages))
        if user is not None:
            share += self.language_counts[user].toarray().ravel()
        total = share.sum()
        if len(device):
            share[device] += DEVICE_LANGUAGE_WEIGHT / len(device)
            total += DEVICE_LANGUAGE_WEIGHT
        return share / total if total else share

    def read_languages(self, share: np.ndarray | None) -> np.ndarray | None:
        """The languages someone reads, judging by their share, or None when nothing says."""
        if share is None:
            return None
        known = share.copy()
        if self.undetermined >= 0:
            known[self.undetermined] = 0
        if not known.any():
            return None
        return np.flatnonzero(known >= READ_LANGUAGE_SHARE * known.sum())

    def popularity(self, items: np.ndarray, t: int) -> np.ndarray:
        return self.history.count_before(items, t).astype(float)

    def trending(self, items: np.ndarray, t: int) -> np.ndarray:
        age_hours = (t - self.ds.item_created[items]) / 3600
        return self.popularity(items, t) / (age_hours + 2) ** 1.5

    def content_taste(self, user: int) -> np.ndarray | None:
        """Mean vector of what the user engaged with before `train_end`, or None without any."""
        if self.ds.vectors is None:
            return None
        lo, hi = np.searchsorted(self._trained_users, [user, user + 1])
        rows = self.ds.vector_index[self._trained_items[lo:hi]]
        rows = rows[rows >= 0]
        if len(rows) == 0:
            return None
        mean = self.ds.vectors[rows].astype(np.float32).mean(axis=0)
        return mean / np.linalg.norm(mean)

    def content_similarity(self, items: np.ndarray, taste: np.ndarray) -> np.ndarray:
        """Cosine between each item and a taste, -1 for items without a vector."""
        rows = self.ds.vector_index[items]
        similarity = self.ds.vectors[np.maximum(rows, 0)].astype(np.float32) @ taste
        similarity[rows < 0] = -1
        return similarity

    def user_similarity(self, user: int) -> np.ndarray:
        """Cosine between the user's author tastes and everyone else's."""
        similarity = (self.taste @ self.taste[user].T).toarray().ravel()
        similarity[user] = 0
        return similarity


def _normalize_rows(m: sparse.csr_matrix) -> sparse.csr_matrix:
    norms = np.sqrt(np.asarray(m.multiply(m).sum(axis=1)).ravel())
    norms[norms == 0] = 1
    return sparse.diags(1 / norms) @ m


def _shrunk_mean(
    groups: np.ndarray, n_groups: int, ds: Dataset, train_end: int, prior_weight: float = 5
) -> np.ndarray:
    """Engagements an item of each group (an author, a domain) usually gets, shrunk toward the global mean
    for groups with few items."""
    trained_items = ds.item_created < train_end
    item_counts = np.bincount(groups[trained_items], minlength=n_groups)
    on_trained = (ds.eng_ts < train_end) & trained_items[ds.eng_item]
    engagement_counts = np.bincount(groups[ds.eng_item[on_trained]], minlength=n_groups)
    global_mean = engagement_counts.sum() / max(item_counts.sum(), 1)
    return (engagement_counts + prior_weight * global_mean) / (item_counts + prior_weight)


RRF_K = 60


def positions(scores: Scores, rng: np.random.Generator) -> np.ndarray:
    """Position of each candidate in the ranking, 0 first, exact ties broken at random."""
    primary, secondary = scores if isinstance(scores, tuple) else (scores, np.zeros_like(scores))
    order = np.lexsort((rng.random(len(primary)), -secondary, -primary))
    result = np.empty(len(primary))
    result[order] = np.arange(len(primary))
    return result


@dataclass
class Ranker:
    name: str
    for_user: Callable[[int], Scorer]


def baselines(signals: Signals, rng: np.random.Generator) -> list[Ranker]:
    ds = signals.ds

    def random(user):
        return lambda items, t: rng.random(len(items))

    def popularity(user):
        return signals.popularity

    def trending(user):
        return signals.trending

    def newest(user):
        return lambda items, t: ds.item_created[items] - t

    def reach(user):
        def score(items, t):
            return (signals.popularity(items, t) + 1) / (signals.author_mean[ds.item_author[items]] + 1)

        return score

    def follows(user):
        followed = ds.followed_by(user)

        def score(items, t):
            return np.isin(ds.item_author[items], followed).astype(float), signals.trending(items, t)

        return score

    def affinity(user):
        row = signals.affinity[user].toarray().ravel()
        return lambda items, t: (row[ds.item_author[items]], signals.trending(items, t))

    def co_engagement(user):
        similarity = signals.user_similarity(user)

        def score(items, t):
            engagers, owner = signals.history.engagers_before(items, t)
            total = np.bincount(owner, weights=similarity[engagers], minlength=len(items))
            return total, signals.trending(items, t)

        return score

    def content(user):
        taste = signals.content_taste(user)

        def score(items, t):
            similarity = np.zeros(len(items)) if taste is None else signals.content_similarity(items, taste)
            return similarity, signals.trending(items, t)

        return score

    def fused(*makers):
        def make(user):
            parts = [m(user) for m in makers]

            def score(items, t):
                return sum(1 / (RRF_K + positions(part(items, t), rng)) for part in parts)

            return score

        return make

    blend = fused(follows, affinity, co_engagement, trending)
    rankers = [
        Ranker("random", random),
        Ranker("popularity", popularity),
        Ranker("newest", newest),
        Ranker("trending", trending),
        Ranker("reach-corrected", reach),
        Ranker("follows", follows),
        Ranker("author affinity", affinity),
        Ranker("co-engagement", co_engagement),
        Ranker("blend", blend),
    ]
    if ds.vectors is not None:
        rankers += [
            Ranker("content", content),
            Ranker("blend + content", fused(follows, affinity, co_engagement, trending, content)),
        ]
    return rankers
