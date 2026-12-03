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

- At first launch it makes a keypair and keeps it in the Keychain or Keystore, so the feed can learn from someone who never signed up. A key the phone holds but cannot read is never replaced on its own: the app says so, and offers to try again or, once the viewer confirms, to start over with a new key. On Android nothing goes into backups or moves to a new phone, whose Keystore could not open the key: the key moves through its backup.
- It asks the server for pages of notes, each request signed with NIP-98 by that key, and sends the device's languages. It asks for content marked sensitive only once the viewer turns it on in the settings.
- Each note takes the whole screen. Text gets larger the shorter it is, and long notes open in full. An article (NIP-23) shows its summary in the feed and opens in full, its Markdown drawn as headings, lists, quotes, code, tables, links and images. Images are decoded at screen width and the next two are fetched ahead, profile pictures at the size of their circle and custom emoji at the height of the text. They are kept on disk between launches, up to 300 MB, the least recently seen dropped first. Several images scroll sideways. A tap opens them full screen, where a pinch or a double tap zooms and a swipe up or down closes them; so do the images of an article. Custom emoji (NIP-30) show as images. A note's age shows in minutes, hours, days, months or years.
- A tap on the author opens their profile: their banner, picture, name, a button to follow them, NIP-05 address once their domain confirms it, npub, website and bio, then their latest notes, one per screen like the feed. Following adds them to the viewer's follow list (NIP-02). The profile and notes come from the author's write relays (NIP-65) and Lode's. Replies are left out, and so is content marked sensitive unless the viewer turned it on, by the feed server's rule. Time spent there is not sent to the server.
- Videos play through a pool of three media_kit players, reused rather than made per video: the one on screen plays in a loop, the next one is already loaded, the previous one stays loaded. A tap pauses. Leaving the app pauses, and coming back plays again only what was playing. Under the video, a bar shows where it is and seeks when dragged, and a button cuts the sound of every video until it is pressed again, across launches.
- A heart next to the author, or a double tap on the note, likes it. Telling a double tap from a tap never holds back the buttons, links or the pause of a video, whose second tap plays it again; only a tap on an image or a YouTube video, which leaves the note, waits to be sure. A like is a NIP-25 reaction signed by the app's key, sent to relays the Lode server reads (so the ranking learns from it) and to the author's read relays (NIP-65), four at a time until one accepts, since many lists start with paid, private or dead relays. Tor and cleartext addresses are skipped. In debug builds each send logs what every relay answered. Tapping the heart again deletes the like (NIP-09). The heart changes at once and goes back, with a message, only when no relay accepted. The last 1,000 likes are kept on the phone, so a heart stays filled after a restart and can still be taken back.
- Next to the heart, a button shares a link to the note on njump.me, which any browser opens and which names the note for Nostr apps (an nevent, or an naddr for an article). The menu beside it offers:
  - Not interested: the note gives way to a message, and its view tells the feed server so, privately.
  - Report: a NIP-56 report with its reason, and the note hides. Its message offers to block the author.
  - Block the author: their notes hide at once, those ahead in the feed leave it, and they never come back. They go into the viewer's mute list (NIP-51), in a public `p` tag the feed server reads. The message in place of their note can undo it, and so can the list of blocked authors in the settings.
- The follow and mute lists are read from the viewer's write relays (NIP-65), indexers and Lode's relays, and a change goes out as a new version of the newest one found, keeping everything else in it. While no relay answers, nothing goes out, since a list made from nothing would replace the viewer's real one. Like a like, a change shows at once and goes back, with a message, when no relay takes it. Everything the viewer publishes also goes to their own write relays.
- The settings open from the top corner of the feed. They hold the sensitive content switch, the blocked authors and the key: a backup locked with a password (NIP-49 ncryptsec) or shown as an nsec, and a restore from either, which replaces the phone's key and starts the feed over. After the third like, the app suggests the backup once, since the account now has something to lose.
- How long each note stays on screen is timed, without the time spent outside the app or in the settings, and sent to the server in batches. Each view also says whether the viewer shared the note or opened its author, and for a video how long it played, replays included, out of its length. A batch that fails goes back in the queue. Views stay on disk until the server takes them, so those the system cut short go out on the next launch. Reading a note's article or its author's profile counts as time on that note.

## Tests

```bash
flutter test                                                       # unit tests
flutter test integration_test -d <simulator id>                    # plays a real Nostr clip, needs the network
```
