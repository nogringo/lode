# Lode server

Collects what people who take part in Nostr in good faith publish into Postgres, measures what the data looks like, and scores rankers offline before any app exists. See [docs/cold-start.md](../docs/cold-start.md) for the ranking design.

## Run

Requires [uv](https://docs.astral.sh/uv/) and Docker.

```sh
docker compose up -d          # Postgres 18 with pgvector, on localhost:5432
uv run lode ingest --days 30  # the last 30 days, then what is new every 10 minutes; Ctrl+C to stop
uv run lode lists             # latest profile and lists of everyone who engaged, however old
uv run lode stats             # what the collected data looks like
uv run lode embed             # text embeddings of content, engaged items first, if installed
uv run lode texts             # the language, look-alike letters and first link of each piece of content
uv run lode evaluate          # offline scores of every ranker
uv run lode recall            # what the feed server's preselection would have found
uv run lode serve             # the feed over HTTP, on localhost:8000
uv run pytest
```

Embeddings are optional, and off unless asked for. `uv sync --extra embeddings` installs what `lode embed` needs, PyTorch included, and `--embeddings` makes `lode serve`, `lode evaluate` and `lode recall` use them.

`DATABASE_URL` overrides the default connection string. Relays and kinds live in [src/lode/config.py](src/lode/config.py); `--relay URL` (repeatable) replaces the relay list for one run.

## Who it reads

Lode does not read all of Nostr. It asks relays for what 83,674 keys publish (2026-12-25): the 18,949 of [nostr-allowlist](https://github.com/nogringo/nostr-allowlist), reviewed one by one, and the 64,725 of its [halo](https://github.com/nogringo/agate), that at least two of them follow. Content, reactions, follows and reports from anyone else are never stored, and a zap counts only when its sender is one of them. `LODE_ALLOWLIST_URL` and `LODE_HALO_URL` point to other lists. Both are read when `lode ingest` starts, so restart it to pick up their changes.

Each relay is read in sweeps, one every 10 minutes, with 500 keys per request. A sweep looks back one hour before the last one, for events that reach a relay late.

## What it stores

- `events`: every valid event of the configured kinds. Signatures are checked before storage. Replaceable and addressable events keep only their latest version (NIP-01). Content kinds are capped at `CONTENT_PER_AUTHOR_PER_DAY` (300) per author per UTC day: on 2026-12-02, 168 authors posted 94% of all top-level notes, as random strings and encrypted payloads, while the most active humans stayed under about 230. The cap is counted in memory, so a restart can let an author store up to another 300 for the same day.
- `interactions`: one row per reaction, dislike, repost, zap, reply, comment, quote, highlight or report, with who did it and what it targets. Follow, mute and bookmark lists stay in `events` for now.
- `embeddings`: one [multilingual-e5-small](https://huggingface.co/intfloat/multilingual-e5-small) vector (384 dimensions, half precision) per top-level content item, from its title, summary and text, with links shrunk to their domain. An Apple GPU embeds about 900 items a second; `lode embed` only embeds what has no vector yet.
- `texts`: what the text of each top-level content item says about it.
  - `lang`: its language, detected by fastText (fast-langdetect) on its text without links, Nostr references or custom emoji. Any kana makes it Japanese and any hangul Korean, since fastText reads a Japanese sentence holding a few English words as English. Text made mostly of Chinese characters is Chinese unless fastText says Japanese or Korean, since it reads some of it as French or German. Too little text, such as an image alone or "gm", is `und`.
  - `lookalike`: whether a word mixes Latin letters with Greek, Cyrillic, Armenian, Cherokee or Coptic letters that look like them, as phishing does ("ᎩΟur Ꮪolana wallet").
  - `sensitive`: whether it is marked sensitive: a content warning (NIP-36, or a NIP-32 `content-warning` label), an adult topic, the 🔞 sign, or media flagged `sensitive=true` as the Misskey bridge does.
  - `payload`: whether it is machine output posted as a note rather than something to read: a JSON document, or one long token of base64, hex and the like (32 characters or more, with a digit), as apps publish for presence, WebRTC signaling and encrypted messages. Links and Nostr references are not payloads. On 2026-12-03 they were 5% of top-level content, and 56% of the content with no detectable language over the last two days, where they crowded out pictures.
  - `media`: whether it carries a picture or a video: a picture or video kind (NIP-68, NIP-71), an `imeta` tag (NIP-92), or a link to an image or video file. Only these fill the share of a newcomer's feed kept for content every language can read: on 2026-12-03, two thirds of the content with no detectable language had no picture or video, mostly bot output and phishing whose look-alike letters defeat language detection. A table made before this column has its rows read again by the next `lode texts`.
  - `domain`: the host of its first link. On 2026-12-02, one phishing campaign linking a single domain had posted 498,000 top-level notes from 2,001 keys, 16% of all content, each key staying under the daily cap.
- `seen`: which relay delivered which event, to judge which relays are worth reading.

## Offline evaluation

`lode evaluate` replays the last 7 days. Each engagement (reaction, repost, zap, quote, comment, highlight) on content published in the 3 days before it becomes a case: the engaged item is hidden among 999 other items published in the same window, and every ranker orders the 1,000 using only what was known before the engagement. A ranker scores well when the engaged item lands near the top.

- Replies do not count as engagements: their sign is unknown, and reply spam inflates them.
- Negatives come from two pools. `river` draws from everything published, machine output included, so it mostly measures junk filtering. `engaged` draws only from items someone else engaged with, so it measures personalization.
- Each pool is drawn twice. Plain, the negatives are scored at the time of the engagement, so freshness counts: people mostly engaged with notes minutes old, because Nostr clients show the newest first, and `newest` alone scores well. `same age` scores each negative at the moment it was as old as the engaged item, so freshness tells nothing apart and only taste is left.
- Results are split by segment. `new author` (an author the user never engaged with before the test week) and `first engagement` (an item nobody had engaged with yet) matter most for Lode: they measure discovery, where popularity knows nothing. `unfollowed author` measures whether a ranker finds content outside the follow graph. Expect `followed author` to favor the follows ranker, since people mostly engaged with what their current client showed them.
- Profiles (who engaged with which authors, and how much) are learned before the test week. Follow lists are the latest known, which may postdate an engagement.

Two learned rankers combine every signal instead of fusing them with fixed weights: a logistic regression, whose weights are logged, and gradient-boosted trees. Spam has no layer of its own: like anything else, it fails because the rankers learn what people engage with, and people do not engage with it. Three features let them tell it apart: how often items linking the same domain get engaged with, how old the author's key is, and look-alike letters. They train on the week before the test week (`--fit-days`), with profiles frozen at its start, exactly as the test freezes them at its own start, so nothing from the test leaks in. Each training engagement sits beside 100 items drawn from both pools. `--fit-cases 0` skips them.

## Feed server

`lode serve` answers feed requests over HTTP. Every request is signed with [NIP-98](https://github.com/nostr-protocol/nips/blob/master/98.md): the `Authorization` header carries a kind 27235 event whose `u` tag is the full request URL and whose `method` tag is the HTTP method, created within 60 seconds of the request. Requests with a body add a `payload` tag holding the body's SHA-256. Each signature is accepted once. Behind a proxy, `LODE_PUBLIC_URL` gives the base URL clients sign. The signer's pubkey is the viewer: a key generated silently on first launch works like any other.

- `GET /feed?limit=10&lang=fr,en&sensitive=false` returns the next items, best first: `{"events": [...], "profiles": {"<pubkey>": {...}}}`. Events are the signed Nostr events, so the app can check them; profiles are their authors' latest kind 0, when known. `lang` lists the device's languages: for a newcomer they decide which trending, fresh and random items are offered, along with pictures and videos whose text has no detectable language, and for anyone else they count as five engagements in those languages. Machine payloads are never offered. Content marked sensitive only reaches viewers who have engaged with such content before, or who set `sensitive=true`. An item never comes back once viewed, nor within 30 minutes of being served. Authors in the viewer's mute list (kind 10000) never appear, one author fills at most one slot per page, and no two texts on a page open with the same 24 characters, which breaks up bot families posting one template from many keys.
- `POST /views` with `{"views": [{"id": "<event id>", "at": <unix seconds>, "ms": <time on screen>}]}` records what the viewer saw and for how long, up to 500 views per request. A view with `"dismissed": true` is one the viewer ended by saying they are not interested in the item; it stays private to the server. A view also says whether the viewer shared the item (`"shared": true`) or opened its author's profile from it (`"opened_profile": true`), and for a video how long it played, replays included (`"played_ms"`), out of its length (`"video_ms"`). The server keeps one view per item and start second, so a view sent twice counts once.
- `GET /health` says whether a snapshot is loaded.

Every 15 minutes (`--refresh-minutes`), the server rebuilds its snapshot in the background: it reads the language of what was collected since the last one, as `lode texts` does, loads the database, retrains the trees on the last week exactly as `lode evaluate` does, and indexes the candidates. A request then preselects a few thousand items published in the last 3 days, from seven sources: recent items of followed authors, of the authors the viewer engaged with most, items that people with similar tastes engaged with, items whose text resembles what the viewer liked (with embeddings only), trending items, the newest items, and a random sample. The trees rank them.

Newcomers, whom nothing is known of but their device's languages, have trees of their own. They learn from the same engagements, with each person described as if they had just arrived: trees that never met an empty profile rank one almost at random. Two thirds of every page then go to items in the newcomer's languages, as long as there are some, or pictures that need no language would fill the first pages in the less common ones. On 2026-12-25, replaying a week for newcomers whose language is known, the item they engaged with came in the top 10 for 12% of cases, against 1.6% to 5.5%, depending on the random seed, with the trees of everyone else.

With `--embeddings`, the server also embeds new content before each rebuild, and ranks by what texts say. It does without them by default: on 2026-12-25, replaying a week four times with and without them showed no difference beyond chance, for known people, newcomers and items nobody had engaged with yet. They cost little to compute, though: without a GPU, two cores of a Mac embed about 290 items a second, for some 300 new ones every 15 minutes.

`lode recall` replays the test week through this preselection, to see which sources find the items people actually engaged with.

Not there yet: items published since the last snapshot wait for the next one, views do not feed the model yet, and exploration (Thompson sampling, as [docs/cold-start.md](../docs/cold-start.md) describes) is reduced to the random sample.
