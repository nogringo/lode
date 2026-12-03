import 'package:material_ui/material_ui.dart';

import 'feed_controller.dart';
import 'likes.dart';
import 'note_content.dart';
import 'note_view.dart';
import 'video_pool.dart';

/// Lets a pager pause its videos while another screen covers it.
final pagerRoutes = RouteObserver<ModalRoute<void>>();

/// Notes one per screen, swiped vertically: the video on screen plays, the
/// ones a swipe away load, and the next images decode ahead.
class NotePager extends StatefulWidget {
  const NotePager({
    super.key,
    required this.items,
    required this.likes,
    this.header,
    this.footer,
    this.onPageShown,
    this.onAuthorTap,
  });

  final List<FeedItem> items;
  final Likes likes;

  /// A page before the notes.
  final Widget? header;

  /// A page after the notes.
  final Widget? footer;

  /// The index in [items] of the page now shown: -1 for the [header],
  /// `items.length` for the [footer].
  final ValueChanged<int>? onPageShown;

  final ValueChanged<FeedItem>? onAuthorTap;

  @override
  State<NotePager> createState() => _NotePagerState();
}

class _NotePagerState extends State<NotePager> with RouteAware {
  late final AppLifecycleListener _lifecycle;
  final _videos = VideoPool<MediaKitPlayer>(MediaKitPlayer.new);
  int _index = 0;

  // The first image of the notes just below, decoded before they show.
  static const _precacheAhead = 2;

  int get _offset => widget.header == null ? 0 : 1;

  @override
  void initState() {
    super.initState();
    _index = -_offset;
    _lifecycle = AppLifecycleListener(
      onHide: _videos.hide,
      onShow: _videos.show,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusVideos());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context) case final route?) {
      pagerRoutes.subscribe(this, route);
    }
  }

  // A page that was loading may turn into a video under the viewer's eyes.
  @override
  void didUpdateWidget(NotePager oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusVideos();
    });
  }

  @override
  void didPushNext() => _videos.covered = true;

  @override
  void didPopNext() => _videos.covered = false;

  @override
  void dispose() {
    pagerRoutes.unsubscribe(this);
    _lifecycle.dispose();
    _videos.dispose();
    super.dispose();
  }

  Uri? _videoAt(int index) {
    final items = widget.items;
    if (index < 0 || index >= items.length) return null;
    return items[index].content.media
        .where((m) => m.type == MediaType.video)
        .firstOrNull
        ?.url;
  }

  void _focusVideos() {
    _videos.focus(_videoAt(_index), [
      ?_videoAt(_index + 1),
      ?_videoAt(_index - 1),
    ]);
  }

  void _onPageChanged(int page) {
    _index = page - _offset;
    widget.onPageShown?.call(_index);
    _focusVideos();
    final items = widget.items;
    for (
      var i = _index + 1;
      i <= _index + _precacheAhead && i < items.length;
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
    final NotePager(:items, :header, :footer) = widget;
    final offset = _offset;
    return PageView.builder(
      scrollDirection: Axis.vertical,
      onPageChanged: _onPageChanged,
      itemCount: offset + items.length + (footer == null ? 0 : 1),
      itemBuilder: (context, page) {
        final index = page - offset;
        if (index < 0) return header;
        if (index >= items.length) return footer;
        return NoteView(
          key: ValueKey(items[index].event.id),
          item: items[index],
          videos: _videos,
          likes: widget.likes,
          onAuthorTap: widget.onAuthorTap,
        );
      },
    );
  }
}
