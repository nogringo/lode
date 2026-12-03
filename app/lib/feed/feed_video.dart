import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'note_content.dart';
import 'note_view.dart';
import 'video_pool.dart';

class FeedVideo extends StatelessWidget {
  const FeedVideo({super.key, required this.media, required this.pool});

  final Media media;
  final VideoPool<MediaKitPlayer> pool;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: pool,
      builder: (context, _) {
        final player = pool.playerFor(media.url);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => pool.togglePause(media.url),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (media.poster case final poster?)
                Image(image: feedImage(context, poster), fit: BoxFit.contain),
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
