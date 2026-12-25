import logging
import time
from collections import Counter
from dataclasses import dataclass

import numpy as np

from . import dataset, embed, texts
from .candidates import WITHOUT_TEXT_SHARE, Candidates, keep_share, union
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
    """One snapshot of the database, ready to rank for anyone: profiles, candidate indexes and the trees, those
    for people it knows and those for newcomers."""

    def __init__(self, ds: Dataset, model, newcomer_model, window: int, built_at: int):
        self.ds, self.model, self.newcomer_model, self.built_at = ds, model, newcomer_model, built_at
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
        for a viewer who never engaged with any. Newcomers get a share of items in their languages: in the less
        common ones, pictures that need no language would otherwise fill their first pages."""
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
        newcomer = self._is_newcomer(user)
        model = self.newcomer_model if newcomer else self.model
        scores = model.decision_function(self.features.for_user(user, device)(items, np.full(len(items), t)))
        kept, per_author = [], Counter()
        for i in np.argsort(-scores):
            author = self.ds.item_author[items[i]]
            if per_author[author] >= PER_AUTHOR_PER_PAGE or self.ds.item_ids[items[i]].tobytes() in skip:
                continue
            per_author[author] += 1
            kept.append(i)
        kept = np.array(kept, dtype=np.int64)
        if newcomer and read is not None:
            readable = np.isin(self.ds.item_lang[items[kept]], read)
            kept = keep_share(kept, readable, 1 - WITHOUT_TEXT_SHARE, limit)
        ranked = []
        for i in kept[:limit]:
            found_by = tuple(name for name, found in sources.items() if items[i] in found)
            ranked.append(Ranked(self.ds.item_ids[items[i]].tobytes(), float(scores[i]), found_by))
        return ranked

    def _is_newcomer(self, user: int | None) -> bool:
        """Whether nothing tells the viewer's tastes: no engagement and no follow."""
        if user is None:
            return True
        return self.features.signals.train_engagements[user] == 0 and len(self.ds.followed_by(user)) == 0


def build(dsn: str, content_kinds: list[int], settings: Settings, embeddings: bool = True) -> Feed:
    """Reads and embeds the content collected since the last build, loads the database, trains the trees on the
    last `fit_days` and indexes the candidates. Without `embeddings`, nothing compares what texts say."""
    started = time.monotonic()
    recent = int((settings.fit_days + settings.window_days) * DAY)
    texts.run(dsn, content_kinds)
    if embeddings:
        embed.catch_up(dsn, content_kinds, recent)
    ds = dataset.load(dsn, content_kinds, recent, keys=True, embeddings=embeddings)
    now = int(time.time())
    eligible = eligible_items(ds)
    models = train(ds, now, settings, eligible)
    if not models:
        raise RuntimeError(f"no engagement to learn from in the last {settings.fit_days:g} days")
    newcomer_models = train(ds, now, settings, eligible, newcomers=True)
    feed = Feed(ds, models["trees"], newcomer_models["trees"], int(settings.window_days * DAY), now)
    log.info("feed built in %.0f s: %d items, %d people", time.monotonic() - started, ds.n_items, ds.n_people)
    return feed
