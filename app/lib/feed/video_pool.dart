import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

abstract interface class PoolPlayer {
  void open(Uri url, {required bool play});
  void play();
  void pause();
  set muted(bool value);
  void dispose();

  /// Where the video is, each time it moves.
  Stream<Duration> get positions;
  Duration get length;
}

/// The video [url] on screen played [step] more, out of [length].
typedef OnPlayed = void Function(Uri url, Duration step, Duration length);

/// A few players for the video on screen and the ones a swipe away, so the
/// next one is already loaded and the device never runs out of decoders.
/// Players are reused rather than made per video: making and dropping them
/// while scrolling is what makes video feeds stutter.
class VideoPool<P extends PoolPlayer> extends ChangeNotifier {
  VideoPool(this._create, {this.size = 3, this.onPlayed});

  final P Function() _create;
  final int size;
  final OnPlayed? onPlayed;

  // Longer moves are seeks or a new video, not playback.
  static const _maxStep = Duration(seconds: 2);

  final _urls = <P, Uri>{};
  final _positions = <P, Duration>{};
  final _subscriptions = <StreamSubscription<Duration>>[];
  final _pausedByViewer = <Uri>{};
  Uri? _current;
  bool _hidden = false;
  bool _covered = false;
  bool _muted = false;

  P? playerFor(Uri url) {
    for (final MapEntry(key: player, value: loaded) in _urls.entries) {
      if (loaded == url) return player;
    }
    return null;
  }

  bool isPausedByViewer(Uri url) => _pausedByViewer.contains(url);

  /// The video on screen, if any, and those the viewer may swipe to next.
  void focus(Uri? current, Iterable<Uri> nearby) {
    final wanted = {?current, ...nearby}.take(size).toSet();
    final free = [
      for (final MapEntry(key: player, value: url) in _urls.entries)
        if (!wanted.contains(url)) player,
    ];
    var reassigned = false;
    for (final url in wanted) {
      if (playerFor(url) != null) continue;
      final player = free.isNotEmpty ? free.removeLast() : _make();
      _urls[player] = url;
      _positions.remove(player);
      player.open(url, play: false);
      reassigned = true;
    }
    if (current != _current) _pausedByViewer.clear();
    _current = current;
    _apply();
    if (reassigned) notifyListeners();
  }

  void togglePause(Uri url) {
    if (url != _current) return;
    if (!_pausedByViewer.remove(url)) _pausedByViewer.add(url);
    _apply();
    notifyListeners();
  }

  /// The app left the screen. Coming back plays again only what was playing.
  void hide() {
    _hidden = true;
    _apply();
  }

  void show() {
    _hidden = false;
    _apply();
  }

  /// Another screen is on top: nothing plays until it goes, whatever the app
  /// does meanwhile.
  set covered(bool value) {
    _covered = value;
    _apply();
  }

  /// Whether every video plays without sound.
  set muted(bool value) {
    _muted = value;
    for (final player in _urls.keys) {
      player.muted = value;
    }
  }

  P _make() {
    final player = _create()..muted = _muted;
    _subscriptions.add(
      player.positions.listen((position) => _moved(player, position)),
    );
    return player;
  }

  void _moved(P player, Duration position) {
    final previous = _positions[player];
    _positions[player] = position;
    final url = _urls[player];
    if (previous == null || url == null || url != _current) return;
    final step = position - previous;
    if (step > Duration.zero && step <= _maxStep) {
      onPlayed?.call(url, step, player.length);
    }
  }

  void _apply() {
    for (final MapEntry(key: player, value: url) in _urls.entries) {
      if (url == _current &&
          !_hidden &&
          !_covered &&
          !_pausedByViewer.contains(url)) {
        player.play();
      } else {
        player.pause();
      }
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    for (final player in _urls.keys) {
      player.dispose();
    }
    _urls.clear();
    super.dispose();
  }
}

class MediaKitPlayer implements PoolPlayer {
  MediaKitPlayer() {
    controller = VideoController(player);
    // The simulator renders in software, where mpv 0.36 aborts on rotation
    // metadata: https://github.com/media-kit/media-kit/issues/627
    if (_iosSimulator) {
      (player.platform! as NativePlayer)
          .setProperty('video-rotate', 'no')
          .ignore();
    }
  }

  static final _iosSimulator =
      Platform.isIOS &&
      Platform.environment.containsKey('SIMULATOR_DEVICE_NAME');

  // Short clips need little read-ahead; mpv's default is 32 MB per player.
  final player = Player(
    configuration: const PlayerConfiguration(bufferSize: 16 * 1024 * 1024),
  );
  late final VideoController controller;

  @override
  void open(Uri url, {required bool play}) {
    unawaited(
      player
          .open(Media(url.toString()), play: play)
          .then((_) => player.setPlaylistMode(PlaylistMode.single))
          .onError((_, _) {}),
    );
  }

  @override
  void play() => unawaited(player.play());

  @override
  void pause() => unawaited(player.pause());

  @override
  set muted(bool value) => unawaited(player.setVolume(value ? 0 : 100));

  @override
  void dispose() => unawaited(player.dispose());

  @override
  Stream<Duration> get positions => player.stream.position;

  @override
  Duration get length => player.state.duration;
}
