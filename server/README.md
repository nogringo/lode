# Lode server

Collects content and interactions from Nostr relays into Postgres, measures what the data looks like, and scores rankers offline before any app exists. See [docs/cold-start.md](../docs/cold-start.md) for the ranking design.

## Run

Requires [uv](https://docs.astral.sh/uv/) and Docker.

```sh
docker compose up -d          # Postgres 18 with pgvector, on localhost:5432
uv run lode ingest --days 30  # live, plus a backfill of the last 30 days; Ctrl+C to stop
uv run lode lists             # latest profile and lists of everyone who engaged, however old
uv run lode stats             # what the collected data looks like
uv run lode embed             # text embeddings of content, engaged items first
uv run lode evaluate          # offline scores of every ranker
uv run pytest
```

`DATABASE_URL` overrides the default connection string. Relays and kinds live in [src/lode/config.py](src/lode/config.py); `--relay URL` (repeatable) replaces the relay list for one run.

## What it stores

- `events`: every valid event of the configured kinds. Signatures are checked before storage. Replaceable and addressable events keep only their latest version (NIP-01). Content kinds are capped at `CONTENT_PER_AUTHOR_PER_DAY` (300) per author per UTC day: on 2026-12-02, 168 authors posted 94% of all top-level notes, as random strings and encrypted payloads, while the most active humans stayed under about 230. The cap is counted in memory, so a restart can let an author store up to another 300 for the same day.
- `interactions`: one row per reaction, dislike, repost, zap, reply, comment, quote, highlight or report, with who did it and what it targets. Follow, mute and bookmark lists stay in `events` for now.
- `embeddings`: one [multilingual-e5-small](https://huggingface.co/intfloat/multilingual-e5-small) vector (384 dimensions, half precision) per top-level content item, from its title, summary and text, with links shrunk to their domain. An Apple GPU embeds about 900 items a second; `lode embed` only embeds what has no vector yet.
- `seen`: which relay delivered which event, to judge which relays are worth reading.

## Offline evaluation

`lode evaluate` replays the last 7 days. Each engagement (reaction, repost, zap, quote, comment, highlight) on content published in the 3 days before it becomes a case: the engaged item is hidden among 999 other items published in the same window, and every ranker orders the 1,000 using only what was known before the engagement. A ranker scores well when the engaged item lands near the top.

- Replies do not count as engagements: their sign is unknown, and reply spam inflates them.
- Negatives come from two pools. `river` draws from everything published, machine output included, so it mostly measures junk filtering. `engaged` draws only from items someone else engaged with, so it measures personalization.
- Each pool is drawn twice. Plain, the negatives are scored at the time of the engagement, so freshness counts: people mostly engaged with notes minutes old, because Nostr clients show the newest first, and `newest` alone scores well. `same age` scores each negative at the moment it was as old as the engaged item, so freshness tells nothing apart and only taste is left.
- Results are split by segment. `new author` (an author the user never engaged with before the test week) and `first engagement` (an item nobody had engaged with yet) matter most for Lode: they measure discovery, where popularity knows nothing. `unfollowed author` measures whether a ranker finds content outside the follow graph. Expect `followed author` to favor the follows ranker, since people mostly engaged with what their current client showed them.
- Profiles (who engaged with which authors, and how much) are learned before the test week. Follow lists are the latest known, which may postdate an engagement.

Two learned rankers combine every signal instead of fusing them with fixed weights: a logistic regression, whose weights are logged, and gradient-boosted trees. They train on the week before the test week (`--fit-days`), with profiles frozen at its start, exactly as the test freezes them at its own start, so nothing from the test leaks in. Each training engagement sits beside 100 items drawn from both pools. `--fit-cases 0` skips them.
