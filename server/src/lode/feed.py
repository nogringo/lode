import logging
import time
from collections import Counter
from dataclasses import dataclass

import numpy as np

from . import dataset
from .candidates import Candidates, union
from .dataset import Dataset
from .evaluate import DAY, Settings, eligible_items, train
from .learned import Features
from .rankers import Signals

log = logging.getLogger(__name__)

# The first pages double as a questionnaire, so one author never fills a page.
PER_AUTHOR_PER_PAGE = 1


@dataclass(frozen=True)
class Ranked:
    event_id: bytes
    score: float
    sources: tuple[str, ...]


class Feed:
    """One snapshot of the database, ready to rank for anyone: profiles, candidate indexes and the trees."""

    def __init__(self, ds: Dataset, model, window: int, built_at: int):
        self.ds, self.model, self.built_at = ds, model, built_at
        signals = Signals(ds, built_at + 1)
        self.features = Features(signals)
        self.candidates = Candidates(signals, window, float32_after=built_at - window)
        keys = ds.people.tobytes()
        self.people = {keys[i * 32 : (i + 1) * 32]: i for i in range(len(ds.people))}
        self.language_codes = {lang: code for code, lang in enumerate(ds.languages or [])}

    def rank(
        self,
        viewer: bytes,
        t: int,
        limit: int,
        skip: set[bytes],
        muted: set[bytes],
        languages: list[str] = (),
        sensitive: bool = False,
    ) -> list[Ranked]:
        """The `limit` best items for the viewer at time t, leaving out `skip` (event ids) and `muted` (pubkeys).
        `languages` are the device's, as ISO 639 codes. `sensitive` lets content marked sensitive through even
        for a viewer who never engaged with any."""
        user = self.people.get(viewer)
        blocked = np.array([self.people[m] for m in muted if m in self.people], dtype=np.int64)
        device = np.array([self.language_codes[l] for l in languages if l in self.language_codes], dtype=np.int64)
        signals = self.features.signals
        read = signals.read_languages(signals.language_share(user, device))
        shows_sensitive = sensitive or signals.shows_sensitive(user)
        sources = self.candidates.for_user(user, t, np.random.default_rng(), blocked, read, shows_sensitive)
        items = union(sources)
        if not len(items):
            return []
        scores = self.model.decision_function(self.features.for_user(user, device)(items, np.full(len(items), t)))
        ranked, per_author = [], Counter()
        for i in np.argsort(-scores):
            item, author = items[i], self.ds.item_author[items[i]]
            event_id = self.ds.item_ids[item].tobytes()
            if event_id in skip or per_author[author] >= PER_AUTHOR_PER_PAGE:
                continue
            per_author[author] += 1
            found_by = tuple(name for name, found in sources.items() if item in found)
            ranked.append(Ranked(event_id, float(scores[i]), found_by))
            if len(ranked) == limit:
                break
        return ranked


def build(dsn: str, content_kinds: list[int], settings: Settings) -> Feed:
    """Loads the database, trains the trees on the last `fit_days` and indexes the candidates."""
    started = time.monotonic()
    ds = dataset.load(dsn, content_kinds, int((settings.fit_days + settings.window_days) * DAY), keys=True)
    now = int(time.time())
    models = train(ds, now, settings, eligible_items(ds))
    if not models:
        raise RuntimeError(f"no engagement to learn from in the last {settings.fit_days:g} days")
    feed = Feed(ds, models["trees"], int(settings.window_days * DAY), now)
    log.info("feed built in %.0f s: %d items, %d people", time.monotonic() - started, ds.n_items, ds.n_people)
    return feed
