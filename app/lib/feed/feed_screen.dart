import 'package:material_ui/material_ui.dart';

import '../api/lode_api.dart';
import '../l10n/app_localizations.dart';
import 'feed_controller.dart';
import 'likes.dart';
import 'note_content.dart';
import 'note_view.dart';
import 'video_pool.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, required this.controller, required this.likes});

  final FeedController controller;
  final Likes likes;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  late final AppLifecycleListener _lifecycle;
  final _videos = VideoPool<MediaKitPlayer>(MediaKitPlayer.new);
  int _page = 0;

  // The first image of the notes just below, decoded before they show.
  static const _precacheAhead = 2;

  FeedController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _videos.hide();
        controller.onHidden();
      },
      onShow: () {
        _videos.show();
        controller.onShown();
      },
    );
    // A page that was loading may turn into a video under the viewer's eyes.
    controller.addListener(_focusVideos);
    controller.loadMore();
  }

  @override
  void dispose() {
    controller.removeListener(_focusVideos);
    _lifecycle.dispose();
    _videos.dispose();
    super.dispose();
  }

  Uri? _videoAt(int index) {
    final items = controller.items;
    if (index < 0 || index >= items.length) return null;
    return items[index].content.media
        .where((m) => m.type == MediaType.video)
        .firstOrNull
        ?.url;
  }

  void _focusVideos() {
    _videos.focus(_videoAt(_page), [
      ?_videoAt(_page + 1),
      ?_videoAt(_page - 1),
    ]);
  }

  void _onPageChanged(int index) {
    _page = index;
    controller.onPageShown(index);
    _focusVideos();
    final items = controller.items;
    for (
      var i = index + 1;
      i <= index + _precacheAhead && i < items.length;
      i++
    ) {
      final still = items[i].content.media
          .map(
            (m) => switch (m.type) {
              MediaType.image => m.url,
              MediaType.youTube => m.poster,
              MediaType.video => null,
            },
          )
          .nonNulls
          .firstOrNull;
      if (still != null) {
        precacheImage(feedImage(context, still), context, onError: (_, _) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final items = controller.items;
          if (items.isEmpty) return _Status(controller: controller);
          return PageView.builder(
            scrollDirection: Axis.vertical,
            onPageChanged: _onPageChanged,
            itemCount: items.length + 1,
            itemBuilder: (context, index) => index < items.length
                ? NoteView(
                    key: ValueKey(items[index].event.id),
                    item: items[index],
                    videos: _videos,
                    likes: widget.likes,
                  )
                : _Status(controller: controller),
          );
        },
      ),
    );
  }
}

/// What stands where there is no note: loading, an error, or nothing new.
class _Status extends StatelessWidget {
  const _Status({required this.controller});

  final FeedController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (controller.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = controller.error;
    final message = switch (error) {
      null => l10n.feedEmpty,
      LodeApiException(warmingUp: true) => l10n.feedWarmingUp,
      _ => l10n.feedError,
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: controller.loadMore,
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
