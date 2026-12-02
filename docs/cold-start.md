# Cold start

Lode has to choose the next piece of content for someone it may know nothing about, among content nobody has reacted to yet. This document describes how it does that.

## Constraints

These product decisions shape the design:

- Ranking runs on a server Lode controls. The app sends scroll behavior to it.
- The viewer comes first. A piece of content is shown when we predict this viewer wants to see it, even if it has no likes at all. Fairness to creators follows from that rule and never overrides it.
- There is no separate moderation layer: Lode shows what the user wants to see. Spam has to fail through the same mechanism as everything else.
- Lode works without a Nostr account, and interactions publish Nostr events.

## Lode never starts fully cold

There are three cold starts: the server on launch day, a new user, and a new piece of content. Nostr helps with all three because its social graph is public. A closed platform has to build its interest graph from scratch. Lode inherits one.

## 1. The server on launch day

Nostr already holds millions of public interactions. Every pubkey that has reacted to something is a user whose tastes are partly known. From these interactions we train a model that places pubkeys and content in a single taste space, before Lode has its first user.

### Signals

Each signal is weighted by what it costs the person who sends it.

| Signal | Kind | Reading |
| --- | --- | --- |
| Zap | 9735 | Strong positive: it costs money. The sender is in the embedded zap request. |
| Highlight | 9802 | Strong positive: it costs effort. |
| Bookmark | 10003 | Strong positive. |
| Repost | 6, 16 | Positive. |
| Reply | 1, 1111 | Engagement of unknown sign: a reply can be a disagreement. |
| Reaction | 7 | Weak positive. A `-` reaction is a dislike (NIP-25). |
| Follow | 3 | Positive, about the author. |
| Interests | 10015 | Topic hints (`t` tags). |
| Mute | 10000 | Negative, about an author, a topic or a word. |
| Report | 1984 | Negative. |

### Correcting popularity bias

On Nostr, reactions measure an author's reach as much as the quality of their content. Five reactions on a note from an author with 20 followers say more than 50 reactions for an author with 50,000. Lode scores engagement against the engagement expected from the author's reach, never on raw counts. This is what lets small authors compete.

## 2. A new user

### Identity: a silent keypair

At first launch the app generates a Nostr keypair without asking anything. The user has a Nostr account without knowing it, and can export it later.

- The key lives in the platform's secure storage (Keychain, Keystore).
- The pubkey is the user's identity on Lode's server. The app authenticates with NIP-98 HTTP Auth, so the server needs no account system of its own.
- Interactions are signed and published from the first like. They are public from that moment, which is accepted.
- The app does not publish a profile (kind 0) until the user picks a name.
- The app offers to back up the key once the user has something to lose, for example after a few likes, not at launch. Losing the device without a backup loses the account.
- When someone later signs in with an existing npub, the Lode history of the generated key is merged into that npub.

### With an existing Nostr identity

A user who brings an npub is not cold at all. Reading their public history needs nothing to be signed: follows, reactions, zaps, bookmarks, language, interests. That places them in the taste space before their first swipe, so the very first item is already personal.

### Without one: the feed is the questionnaire

There is no onboarding screen. The first items do the work a questionnaire would.

- Immediate context comes first: the device language, which matters a lot on Nostr where large communities write in Japanese, Portuguese or German. If the user arrived through a shared note, that note is the first signal.
- The first items (around 15) are chosen to be excellent and as different from one another as possible: one per large region of the taste space, across every format. Each swipe is a measurement. A long stop narrows the search, a fast skip rules out a region. It works like twenty questions where every question is content worth seeing anyway.
- Each next item is picked for what it teaches as well as for how likely it is to please. The balance shifts toward pleasing as the profile firms up.

### Reading the signals

Raw dwell time means little on its own:

- Normalize it by format and length: 4 seconds is a lot on a short note and nothing on an article.
- For videos, use completion rate and replays.
- Count swipe-backs, profile opens and shares as positive.
- Model format preference apart from topic preference. A fast skip on a video may mean "not videos" rather than "not this topic".

## 3. A new piece of content

### A prior from the content itself

An embedding of the content (multilingual text, images, video frames) places a new note next to similar content whose reception is already known. So Lode can predict that a note with zero likes will please someone. The author's track record on Lode, when there is one, sharpens that prior.

### A targeted test

New content is shown first to the few users whose tastes are closest to it, the ones most likely to love it. Depending on how they react, it reaches a wider audience or stops there. The cost of exploration falls on the viewers most likely to enjoy it, so putting the viewer first and being fair to creators stop pulling in opposite directions.

### Rates, not counts

Lode sees what Nostr cannot: impressions and skips. Nostr has no impressions at all and almost no negative signals (the `-` reaction is rare). Lode therefore measures rates, such as likes per view within the right audience, instead of totals. A rate does not depend on follower count, which makes fairness to creators structural rather than a quota.

### An exploration budget per author

The exploration budget is allocated per author, not per note. A bot posting 10,000 notes gets the same small budget as a person posting one, and the budget grows with the author's track record. This is how spam is handled without a moderation layer: it fails its first test and never reaches a wider audience.

## One mechanism

Users and content live in the same space. Every (user, content) pair has an estimated appeal and an uncertainty. The feed picks what is most likely to please while betting a little on what is uncertain (Thompson sampling). A new user is high uncertainty on the user side, a new note is high uncertainty on the content side, and the same machinery handles both.

## Not decided yet

- Which embedding models to use for text, images and video.
- The size of each audience tier in the targeted test, and the result that widens it.
- The dwell thresholds that count as a fast skip or a long stop, per format.
- How far back in time to index content.
