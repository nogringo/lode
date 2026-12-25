import numpy as np

from .rankers import Signals

# What each source may add. Together they stay around a few thousand items, which the trees score in tens of ms.
PER_AUTHOR = 10
FOLLOWED = 1000
AFFINE_AUTHORS = 100
SIMILAR_USERS = 200
CO_ENGAGED = 500
CONTENT = 500
TRENDING = 300
FRESH = 300
EXPLORE = 200
SOURCES = ["follows", "affinity", "co-engagement", "content", "trending", "fresh", "explore"]
# With known languages, the sources that know nothing of the user give this share of their slots to pictures and
# videos without readable text, which every language can read; they would flood the rest, being far more numerous.
WITHOUT_TEXT_SHARE = 1 / 3

_CHUNK = 65536
_EMPTY = np.empty(0, dtype=np.int64)


class _Index:
    """Values grouped by key and sorted by time, to fetch a key's values within a time range."""

    def __init__(self, keys: np.ndarray, times: np.ndarray, values: np.ndarray):
        order = np.lexsort((times, keys))
        self._keys = keys[order].astype(np.int64) * 2**32 + times[order]
        self.values = values[order]

    def between(self, keys: np.ndarray, start: int, end: int, last: int | None = None) -> tuple[np.ndarray, np.ndarray]:
        """Returns the values of each key with start <= time < end, at most the `last` latest per key,
        and for each value the position of its key in `keys`."""
        base = keys.astype(np.int64) * 2**32
        lo = np.searchsorted(self._keys, base + max(start, 0))
        hi = np.searchsorted(self._keys, base + max(end, 0))
        if last is not None:
            lo = np.maximum(lo, hi - last)
        counts = hi - lo
        positions = np.repeat(lo - (np.cumsum(counts) - counts), counts) + np.arange(counts.sum())
        return self.values[positions], np.repeat(np.arange(len(keys)), counts)


class Candidates:
    """Preselects, for a user at time t, the few thousand items worth scoring among everything published in
    the window before t. Each source covers a blind spot of the others: the follow graph, past tastes,
    similar people, similar texts, what is taking off, what just came out, and chance."""

    def __init__(self, signals: Signals, window: int, float32_after: int | None = None):
        ds = signals.ds
        self.signals, self.ds, self.window = signals, ds, window
        self._payload = ds.item_payload
        offered = np.arange(ds.n_items) if ds.item_payload is None else np.flatnonzero(~ds.item_payload)
        self._by_created = offered[np.argsort(ds.item_created[offered], kind="stable")]
        self._created = ds.item_created[self._by_created]
        self._authored = _Index(ds.item_author[offered], ds.item_created[offered], offered)
        self._engaged = _Index(ds.eng_user, ds.eng_ts, ds.eng_item)
        self._vectors = None
        if ds.vectors is not None:
            items = np.flatnonzero(ds.vector_index >= 0)
            row_item = np.empty(len(ds.vectors), dtype=np.int64)
            row_item[ds.vector_index[items]] = items
            order = np.argsort(ds.item_created[row_item], kind="stable")
            already_sorted = (order == np.arange(len(order))).all()
            self._vectors = ds.vectors if already_sorted else ds.vectors[order]
            self._vector_items = row_item[order]
            self._vector_created = ds.item_created[self._vector_items]
            # Converting half floats costs more than the product itself, so the serving window is kept converted.
            start = len(order) if float32_after is None else np.searchsorted(self._vector_created, float32_after)
            self._float32_start = int(start)
            self._float32 = self._vectors[start:].astype(np.float32)

    def for_user(
        self,
        user: int | None,
        t: int,
        rng: np.random.Generator,
        muted: np.ndarray = _EMPTY,
        languages: np.ndarray | None = None,
        sensitive: bool = True,
    ) -> dict[str, np.ndarray]:
        """Candidates per source, without the user's own items, what they engaged with before t, muted authors and
        machine payloads. `user` is None for someone the data has never seen. With `languages`, the sources that
        know nothing of the user keep to items in those languages, and to pictures and videos in none. Without
        `sensitive`, content marked sensitive is left out."""
        start = t - self.window
        sources = {}
        if user is not None:
            sources["follows"] = self._recent_from(self.ds.followed_by(user), start, t, FOLLOWED)
            row = self.signals.affinity[user]
            sources["affinity"] = self._recent_from(row.indices[np.argsort(-row.data)[:AFFINE_AUTHORS]], start, t)
            sources["co-engagement"] = self._co_engaged(user, start, t)
            sources["content"] = self._similar_content(user, start, t)
        lo, hi = np.searchsorted(self._created, [start, t])
        recent = self._by_created[lo:hi]
        if languages is not None and self.ds.item_lang is not None:
            lang = self.ds.item_lang[recent]
            shares = [(recent[np.isin(lang, languages)], 1 - WITHOUT_TEXT_SHARE)]
            without_text = recent[lang == self.signals.undetermined]
            if self.ds.item_media is not None:
                # On 2026-12-03, two thirds of them were unreadable text: bot output, phishing, test posts.
                without_text = without_text[self.ds.item_media[without_text]]
            shares.append((without_text, WITHOUT_TEXT_SHARE))
        else:
            shares = [(recent, 1)]
        shares = [(items, share) for items, share in shares if len(items)]
        for name in ("trending", "fresh", "explore"):
            sources[name] = _EMPTY
        for items, share in shares:
            share /= sum(s for _, s in shares)
            trending = self.signals.trending(items, t)
            top = _top(trending, round(TRENDING * share))
            picked = {
                "trending": items[top[trending[top] > 0]],
                "fresh": items[len(items) - round(FRESH * share) :],
                "explore": rng.choice(items, min(round(EXPLORE * share), len(items)), replace=False),
            }
            for name, found in picked.items():
                sources[name] = np.concatenate([sources[name], found])

        blocked = muted if user is None else np.append(muted, user)
        engaged = _EMPTY if user is None else self._engaged.between(np.array([user]), 0, t)[0]
        hidden = self.ds.item_sensitive if not sensitive and self.ds.item_sensitive is not None else None
        return {
            name: items[
                ~np.isin(self.ds.item_author[items], blocked)
                & ~np.isin(items, engaged)
                & (True if self._payload is None else ~self._payload[items])
                & (True if hidden is None else ~hidden[items])
            ]
            for name, items in sources.items()
        }

    def _recent_from(self, authors: np.ndarray, start: int, end: int, limit: int | None = None) -> np.ndarray:
        items, _ = self._authored.between(authors, start, end, last=PER_AUTHOR)
        if limit is not None and len(items) > limit:
            items = items[np.argsort(-self.ds.item_created[items], kind="stable")[:limit]]
        return items

    def _co_engaged(self, user: int, start: int, end: int) -> np.ndarray:
        """What the most similar people engaged with lately, weighted by how similar they are."""
        similarity = self.signals.user_similarity(user)
        nearest = _top(similarity, SIMILAR_USERS)
        nearest = nearest[similarity[nearest] > 0]
        items, owner = self._engaged.between(nearest, start, end)
        # Nostr clocks drift: a reaction can predate the item it targets, which may then lie after `end`.
        created = self.ds.item_created[items]
        fresh = (created >= start) & (created < end)
        items, weights = items[fresh], similarity[nearest][owner[fresh]]
        if not len(items):
            return _EMPTY
        unique, inverse = np.unique(items, return_inverse=True)
        totals = np.bincount(inverse, weights=weights)
        return unique[_top(totals, CO_ENGAGED)]

    def _similar_content(self, user: int, start: int, end: int) -> np.ndarray:
        taste = self.signals.content_taste(user)
        if self._vectors is None or taste is None:
            return _EMPTY
        lo, hi = (int(i) for i in np.searchsorted(self._vector_created, [start, end]))
        similarity = np.empty(hi - lo, dtype=np.float32)
        for begin in range(lo, hi, _CHUNK):
            stop = min(begin + _CHUNK, hi)
            if begin >= self._float32_start:
                block = self._float32[begin - self._float32_start : stop - self._float32_start]
            else:
                block = self._vectors[begin:stop].astype(np.float32)
            similarity[begin - lo : stop - lo] = block @ taste
        return self._vector_items[lo + _top(similarity, CONTENT)]


def keep_share(order: np.ndarray, preferred: np.ndarray, share: float, limit: int) -> np.ndarray:
    """The first `limit` of `order`, best first, where any first n hold at least `share` of preferred items, as long
    as there are some. `preferred` flags the items of `order`."""
    ahead, others = np.flatnonzero(preferred), np.flatnonzero(~preferred)
    chosen, a, b = [], 0, 0
    while len(chosen) < limit and len(chosen) < len(order):
        owed = a < int(share * (len(chosen) + 1))
        if b == len(others) or (a < len(ahead) and (owed or ahead[a] < others[b])):
            chosen.append(ahead[a])
            a += 1
        else:
            chosen.append(others[b])
            b += 1
    return order[chosen]


def union(sources: dict[str, np.ndarray]) -> np.ndarray:
    return np.unique(np.concatenate([_EMPTY, *sources.values()]))


def _top(scores: np.ndarray, k: int) -> np.ndarray:
    """Positions of the k highest scores, in no particular order."""
    if len(scores) <= k:
        return np.arange(len(scores))
    return np.argpartition(-scores, k)[:k]
