# Lode app

The Flutter app people download: a full-screen vertical feed of Nostr notes, ranked for each viewer by the feed server in `../server`.

## Run

Start the feed server first (`uv run lode serve` in `../server`), then:

```bash
flutter run                                                   # iOS simulator: reaches the Mac as localhost
flutter run --dart-define=LODE_SERVER=http://10.0.2.2:8000    # Android emulator
```

The app answers "warming up" until the server has built its first ranking model.

## What it does

- At first launch it makes a keypair and keeps it in the Keychain or Keystore, so the feed can learn from someone who never signed up.
- It asks the server for pages of notes, each request signed with NIP-98 by that key, and sends the device's languages.
- Each note takes the whole screen. Text gets larger the shorter it is, and long notes open in full. Images are decoded at screen width and the next two are fetched ahead. Several images scroll sideways. Custom emoji (NIP-30) show as images.
- Videos play through a pool of three media_kit players, reused rather than made per video: the one on screen plays in a loop, the next one is already loaded, the previous one stays loaded. A tap pauses. Leaving the app pauses, and coming back plays again only what was playing.
- How long each note stays on screen is timed, without the time spent outside the app, and sent to the server in batches. A batch that fails goes back in the queue.

## Tests

```bash
flutter test                                                       # unit tests
flutter test integration_test -d <simulator id>                    # plays a real Nostr clip, needs the network
```
