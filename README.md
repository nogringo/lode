# Lode

An app where you scroll, and each next piece of content is the best Nostr can show you, right now.

## Status

Paused and no longer maintained (December 2026). Lode works end to end on a laptop, but it runs nowhere: a server that collects all of Nostr, embeds it and retrains its ranker every 15 minutes costs more to host than this experiment justifies.

What is here:

- [server](server/README.md): collection from relays into Postgres, text checks that catch spam (phishing look-alike letters, machine payloads, sensitive content, language), an offline evaluation of rankers, and the feed server, authenticated with NIP-98.
- [app](app/README.md): the Flutter feed, with videos, likes, follows, blocks, reports and a key backup, built on dostr.
- [docs/cold-start.md](docs/cold-start.md): the ranking design.

What is missing is listed at the end of the [feed server](server/README.md#feed-server) section: new content waits for the next snapshot, views do not train the model yet, and exploration is reduced to a random sample.

## The problem

Nostr is full of gems, but they are hard to find. Most clients show a chronological feed of the accounts you follow: its quality depends entirely on your follow list, good content stays buried in the past or outside your circle, and every note takes some effort to sort through. Scrolling Nostr feels like work.

## The goal

Like a gold prospector, Lode sifts the Nostr river to keep only the gold, and learns from the way each person scrolls what they enjoy.

- **Personal**: the best content for you, not just the most popular.
- **Everywhere**: gems from all of Nostr, including people you don't follow and older content.
- **Every format** in a single feed: notes, articles, images, videos, highlights, polls.
- **Effortless**: one piece of content at a time, full screen, nothing to decide but swipe.
- **Fair to creators**: good content finds its audience, even when its author has no followers.
