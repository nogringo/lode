import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' show Player;
import 'package:media_kit_video/media_kit_video.dart';

import '../l10n/app_localizations.dart';
import '../settings.dart';
import 'note_content.dart';
import 'note_view.dart';
import 'quick_double_tap.dart';
import 'video_pool.dart';

class FeedVideo extends StatelessWidget {
  const FeedVideo({
    super.key,
    required this.media,
    required this.pool,
    required this.onDoubleTap,
  });

  final Media media;
  final VideoPool<MediaKitPlayer> pool;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: pool,
      builder: (context, _) {
        final player = pool.playerFor(media.url);
        // The second tap of a double tap plays the video again.
        return QuickDoubleTap(
          onTap: () => pool.togglePause(media.url),
          onDoubleTap: onDoubleTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (media.poster case final poster?)
                Image(
                  image: feedImage(context, poster),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              if (player != null)
                Video(
                  controller: player.controller,
                  controls: NoVideoControls,
                  fit: BoxFit.contain,
                  // The poster shows through until the first frame is drawn.
                  fill: Colors.transparent,
                ),
              if (player == null || pool.isPausedByViewer(media.url))
                const Center(
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white70,
                    size: 72,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Where the video [url] is, once it has a player, and the sound switch,
/// which [settings] keep for every video.
class VideoControls extends StatelessWidget {
  const VideoControls({
    super.key,
    required this.url,
    required this.pool,
    required this.settings,
  });

  final Uri url;
  final VideoPool<MediaKitPlayer> pool;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([pool, settings]),
      builder: (context, _) {
        final player = pool.playerFor(url);
        final muted = settings.muted;
        return Row(
          children: [
            Expanded(
              child: player == null
                  ? const SizedBox.shrink()
                  : VideoProgress(
                      key: ObjectKey(player),
                      player: player.player,
                    ),
            ),
            IconButton(
              tooltip: muted ? l10n.unmute : l10n.mute,
              onPressed: () => settings.muted = !muted,
              icon: Icon(
                muted ? Icons.volume_off : Icons.volume_up,
                color: Colors.white,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// How far [player] is in its video. Dragging it seeks.
class VideoProgress extends StatefulWidget {
  const VideoProgress({super.key, required this.player});

  final Player player;

  @override
  State<VideoProgress> createState() => _VideoProgressState();
}

class _VideoProgressState extends State<VideoProgress> {
  late Duration _position = widget.player.state.position;
  late Duration _duration = widget.player.state.duration;
  late final List<StreamSubscription<Duration>> _streams;

  // Where the viewer holds the thumb, from 0 to 1.
  double? _held;

  @override
  void initState() {
    super.initState();
    _streams = [
      widget.player.stream.position.listen(
        (position) => setState(() => _position = position),
      ),
      widget.player.stream.duration.listen(
        (duration) => setState(() => _duration = duration),
      ),
    ];
  }

  @override
  void dispose() {
    for (final stream in _streams) {
      stream.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _duration.inMilliseconds;
    final value =
        _held ??
        (total == 0 ? 0.0 : (_position.inMilliseconds / total).clamp(0.0, 1.0));
    return Semantics(
      label: AppLocalizations.of(context).videoPosition,
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 2,
          activeTrackColor: Colors.white,
          inactiveTrackColor: Colors.white24,
          thumbColor: Colors.white,
          overlayColor: Colors.white24,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        ),
        child: Slider(
          value: value,
          onChanged: total == 0 ? null : (held) => setState(() => _held = held),
          onChangeEnd: (held) {
            unawaited(widget.player.seek(_duration * held));
            setState(() => _held = null);
          },
        ),
      ),
    );
  }
}
