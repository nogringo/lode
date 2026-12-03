import 'package:material_ui/material_ui.dart';

import '../viewer.dart';
import 'feed_controller.dart';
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
    required this.viewer,
    this.header,
    this.footer,
    this.onPageShown,
    this.onAuthorTap,
    this.onDismiss,
    this.onShared,
    this.onVideoPlayed,
  });

  final List<FeedItem> items;
  final Viewer viewer;

  /// A page before the notes.
  final Widget? header;

  /// A page after the notes.
  final Widget? footer;

  /// The index in [items] of the page now shown: -1 for the [header],
  /// `items.length` for the [footer].
  final ValueChanged<int>? onPageShown;

  final ValueChanged<FeedItem>? onAuthorTap;

  /// Offered in each note's menu when set: the viewer is not interested.
  final ValueChanged<FeedItem>? onDismiss;

  final ValueChanged<FeedItem>? onShared;

  /// The video of the note on screen played some more, out of its length.
  final void Function(FeedItem item, Duration step, Duration length)?
  onVideoPlayed;

  @override
  State<NotePager> createState() => _NotePagerState();
}

class _NotePagerState extends State<NotePager> with RouteAware {
  late final AppLifecycleListener _lifecycle;
  late final _videos = VideoPool<MediaKitPlayer>(
    MediaKitPlayer.new,
    onPlayed: _onPlayed,
  );
  int _index = 0;

  // The first image of the notes just below, decoded before they show.
  static const _precacheAhead = 2;

  int get _offset => widget.header == null ? 0 : 1;

  @override
  void initState() {
    super.initState();
    _index = -_offset;
    final Viewer(:settings, :moderation) = widget.viewer;
    _videos.muted = settings.muted;
    settings.addListener(_applySound);
    moderation.addListener(_focusVideos);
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
    widget.viewer.settings.removeListener(_applySound);
    widget.viewer.moderation.removeListener(_focusVideos);
    pagerRoutes.unsubscribe(this);
    _lifecycle.dispose();
    _videos.dispose();
    super.dispose();
  }

  void _applySound() => _videos.muted = widget.viewer.settings.muted;

  // A hidden note plays nothing.
  Uri? _videoAt(int index) {
    final items = widget.items;
    if (index < 0 || index >= items.length) return null;
    if (widget.viewer.moderation.hidden(items[index].event) != null) {
      return null;
    }
    return items[index].content.media
        .where((m) => m.type == MediaType.video)
        .firstOrNull
        ?.url;
  }

  void _onPlayed(Uri url, Duration step, Duration length) {
    if (_videoAt(_index) != url) return;
    widget.onVideoPlayed?.call(widget.items[_index], step, length);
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
          viewer: widget.viewer,
          onAuthorTap: widget.onAuthorTap,
          onDismiss: widget.onDismiss,
          onShared: widget.onShared,
        );
      },
    );
  }
}
