import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/video_pool.dart';

class FakePlayer implements PoolPlayer {
  static int made = 0;
  FakePlayer() {
    made++;
  }

  final opened = <Uri>[];
  bool playing = false;
  @override
  bool muted = false;
  bool disposed = false;

  @override
  void open(Uri url, {required bool play}) {
    opened.add(url);
    playing = play;
  }

  @override
  void play() => playing = true;

  @override
  void pause() => playing = false;

  @override
  void dispose() => disposed = true;

  final _positions = StreamController<Duration>.broadcast(sync: true);

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Duration length = const Duration(seconds: 10);

  void moveTo(int milliseconds) =>
      _positions.add(Duration(milliseconds: milliseconds));
}

Uri video(int n) => Uri.parse('https://cdn.example/$n.mp4');

void main() {
  late VideoPool<FakePlayer> pool;

  setUp(() {
    FakePlayer.made = 0;
    pool = VideoPool(FakePlayer.new, size: 3);
  });

  test('the video on screen plays while the next ones load paused', () {
    pool.focus(video(1), [video(2), video(0)]);
    expect(pool.playerFor(video(1))!.playing, isTrue);
    expect(pool.playerFor(video(2))!.playing, isFalse);
    expect(pool.playerFor(video(2))!.opened, [video(2)]);
  });

  test('swiping on reuses the player left behind, never making more than the pool holds', () {
    pool.focus(video(1), [video(2), video(0)]);
    final behind = pool.playerFor(video(0));
    final next = pool.playerFor(video(2));
    pool.focus(video(2), [video(3), video(1)]);
    expect(FakePlayer.made, 3);
    expect(pool.playerFor(video(2)), same(next));
    expect(pool.playerFor(video(3)), same(behind));
    expect(pool.playerFor(video(0)), isNull);
    expect(next!.opened, [video(2)]);
    expect(next.playing, isTrue);
  });

  test('a tap pauses until the viewer moves on, and the background pauses everything', () {
    pool.focus(video(1), [video(2)]);
    pool.togglePause(video(1));
    expect(pool.playerFor(video(1))!.playing, isFalse);
    pool.focus(video(1), [video(2)]);
    expect(pool.playerFor(video(1))!.playing, isFalse);

    pool.togglePause(video(1));
    pool.hide();
    expect(pool.playerFor(video(1))!.playing, isFalse);
    pool.show();
    expect(pool.playerFor(video(1))!.playing, isTrue);
  });

  test('muting reaches the players there are and those to come', () {
    pool.focus(video(1), []);
    pool.muted = true;
    expect(pool.playerFor(video(1))!.muted, isTrue);
    pool.focus(video(1), [video(2)]);
    expect(pool.playerFor(video(2))!.muted, isTrue);
    pool.muted = false;
    expect(pool.playerFor(video(1))!.muted, isFalse);
  });

  test('a note without video stops the one before it', () {
    pool.focus(video(1), []);
    pool.focus(null, [video(1)]);
    expect(pool.playerFor(video(1))!.playing, isFalse);
  });

  test(
    'the video on screen counts the time it plays, replays included, not seeks',
    () {
      final played = <(Uri, Duration, Duration)>[];
      pool = VideoPool(
        FakePlayer.new,
        onPlayed: (url, step, length) => played.add((url, step, length)),
      );
      pool.focus(video(1), [video(2)]);
      final onScreen = pool.playerFor(video(1))!;
      // 1000 to 9500 is a seek, 9500 to 200 a replay.
      for (final ms in [0, 500, 1000, 9500, 200, 700]) {
        onScreen.moveTo(ms);
      }
      pool.playerFor(video(2))!
        ..moveTo(0)
        ..moveTo(500);

      expect(played.map((p) => p.$1).toSet(), {video(1)});
      expect(
        played.fold(Duration.zero, (sum, p) => sum + p.$2),
        const Duration(milliseconds: 1500),
      );
      expect(played.last.$3, const Duration(seconds: 10));
    },
  );

  test('disposing the pool disposes its players', () {
    pool.focus(video(1), [video(2)]);
    final players = [pool.playerFor(video(1))!, pool.playerFor(video(2))!];
    pool.dispose();
    expect(players.every((p) => p.disposed), isTrue);
  });
}
