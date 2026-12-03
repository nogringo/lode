# Lode app

The Flutter app people download: a full-screen vertical feed of Nostr notes, ranked for each viewer by the feed server in `../server`.

## Run

Start the feed server first (`uv run lode serve` in `../server`), then:

```bash
flutter run
```

The app finds the server at `localhost:8000` on the iOS simulator and at `10.0.2.2:8000` (the Mac, seen from inside) on an Android emulator. Elsewhere, give the address with `--dart-define=LODE_SERVER=http://<host>:8000`.

The app answers "warming up" until the server has built its first ranking model.

## What it does

- At first launch it makes a keypair and keeps it in the Keychain or Keystore, so the feed can learn from someone who never signed up.
- It asks the server for pages of notes, each request signed with NIP-98 by that key, and sends the device's languages. It asks for content marked sensitive only once the viewer turns it on in the settings.
- Each note takes the whole screen. Text gets larger the shorter it is, and long notes open in full. An article (NIP-23) shows its summary in the feed and opens in full, its Markdown drawn as headings, lists, quotes, code, tables, links and images. Images are decoded at screen width and the next two are fetched ahead. They are kept on disk between launches, up to 300 MB, the least recently seen dropped first. Several images scroll sideways. Custom emoji (NIP-30) show as images. A note's age shows in minutes, hours, days, months or years.
- A tap on the author opens their profile: their banner, picture, name, NIP-05 address once their domain confirms it, npub, website and bio, then their latest notes, one per screen like the feed. The profile and notes come from the author's write relays (NIP-65) and Lode's. Replies are left out, and so is content marked sensitive unless the viewer turned it on, by the feed server's rule. Time spent there is not sent to the server.
- Videos play through a pool of three media_kit players, reused rather than made per video: the one on screen plays in a loop, the next one is already loaded, the previous one stays loaded. A tap pauses. Leaving the app pauses, and coming back plays again only what was playing.
- A heart next to the author, or a double tap on the note, likes it: a NIP-25 reaction signed by the app's key, sent to relays the Lode server reads (so the ranking learns from it) and to the author's read relays (NIP-65), four at a time until one accepts, since many lists start with paid, private or dead relays. Tor and cleartext addresses are skipped. In debug builds each send logs what every relay answered. Tapping the heart again deletes the like (NIP-09). The heart changes at once and goes back, with a message, only when no relay accepted. The last 1,000 likes are kept on the phone, so a heart stays filled after a restart and can still be taken back.
- The settings open from the top corner of the feed. They hold the sensitive content switch and the key: a backup locked with a password (NIP-49 ncryptsec) or shown as an nsec, and a restore from either, which replaces the phone's key and starts the feed over. After the third like, the app suggests the backup once, since the account now has something to lose.
- How long each note stays on screen is timed, without the time spent outside the app or in the settings, and sent to the server in batches. A batch that fails goes back in the queue. Reading a note's article or its author's profile counts as time on that note.

## Tests

```bash
flutter test                                                       # unit tests
flutter test integration_test -d <simulator id>                    # plays a real Nostr clip, needs the network
```
