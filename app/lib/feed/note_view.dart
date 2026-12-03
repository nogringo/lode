import 'dart:math';

import 'package:dostr_string_color/dostr_string_color.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../article/article_screen.dart';
import '../l10n/app_localizations.dart';
import '../nostr/profile.dart';
import '../viewer.dart';
import 'age.dart';
import 'disk_image.dart';
import 'feed_controller.dart';
import 'feed_video.dart';
import 'image_viewer.dart';
import 'note_actions.dart';
import 'note_content.dart';
import 'quick_double_tap.dart';
import 'video_pool.dart';

/// Decoded at the width it is drawn, so a feed of large photos stays light.
ImageProvider feedImage(BuildContext context, Uri url) {
  final media = MediaQuery.of(context);
  return ResizeImage(
    DiskImage(url),
    width: (media.size.width * media.devicePixelRatio).round(),
    policy: ResizeImagePolicy.fit,
  );
}

/// A profile picture decoded at the size of its circle: many are full-size
/// photos.
ImageProvider avatarImage(BuildContext context, Uri url, double radius) =>
    CoverImage(
      DiskImage(url),
      side: (2 * radius * MediaQuery.devicePixelRatioOf(context)).ceil(),
    );

class NoteView extends StatelessWidget {
  const NoteView({
    super.key,
    required this.item,
    required this.videos,
    required this.viewer,
    this.onAuthorTap,
    this.onDismiss,
    this.onShared,
  });

  final FeedItem item;
  final VideoPool<MediaKitPlayer> videos;
  final Viewer viewer;
  final ValueChanged<FeedItem>? onAuthorTap;

  /// Offered in the note's menu when set: the viewer is not interested.
  final ValueChanged<FeedItem>? onDismiss;

  final ValueChanged<FeedItem>? onShared;

  void _openArticle(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ArticleScreen(
          item: item,
          viewer: viewer,
          onAuthorTap: onAuthorTap,
          onShared: onShared,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final moderation = viewer.moderation;
    return ListenableBuilder(
      listenable: moderation,
      builder: (context, _) => switch (moderation.hidden(item.event)) {
        final why? => HiddenNote(item: item, why: why, viewer: viewer),
        null => _note(context),
      },
    );
  }

  Widget _note(BuildContext context) {
    final media = item.content.media;
    final video = media.where((m) => m.type == MediaType.video).firstOrNull;
    final images = [
      for (final m in media)
        if (m.type == MediaType.image) m.url,
    ];
    void like() => warnIfUnsent(context, viewer.likes.like(item.event));
    final author = AuthorRow(
      item: item,
      viewer: viewer,
      onTap: onAuthorTap,
      onDismiss: onDismiss,
      onShared: onShared,
    );
    final onReadArticle = item.content.isArticle
        ? () => _openArticle(context)
        : null;
    return QuickDoubleTap(
      onDoubleTap: like,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (media.isNotEmpty) ...[
              _MediaGallery(
                media: media,
                videos: videos,
                onImageTap: (url) =>
                    openImages(context, images, index: images.indexOf(url)),
                onDoubleTap: like,
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          author,
                          if (item.content.parts.isNotEmpty ||
                              item.content.title != null) ...[
                            const SizedBox(height: 8),
                            TruncatedText(
                              content: item.content,
                              fontSize: 16,
                              maxLines: 4,
                              onReadArticle: onReadArticle,
                            ),
                          ],
                          if (video != null)
                            VideoControls(
                              url: video.url,
                              pool: videos,
                              settings: viewer.settings,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ] else
              SafeArea(
                child: Padding(
                  // Clears the button the screen keeps in its top corner.
                  padding: const EdgeInsets.fromLTRB(24, 64, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: FittedText(
                          content: item.content,
                          onReadArticle: onReadArticle,
                        ),
                      ),
                      const SizedBox(height: 16),
                      author,
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _lineHeight = 1.3;

/// [content] filling the space it is given, and opening in full when longer.
/// Without a [fontSize], short notes get large type.
class FittedText extends StatelessWidget {
  const FittedText({
    super.key,
    required this.content,
    this.fontSize,
    this.alignment = AlignmentDirectional.centerStart,
    this.onReadArticle,
  });

  final NoteContent content;
  final double? fontSize;
  final AlignmentGeometry alignment;
  final VoidCallback? onReadArticle;

  double get _fontSize =>
      fontSize ??
      switch (content.plainText.length) {
        <= 80 => 30,
        <= 200 => 24,
        <= 500 => 20,
        _ => 17,
      };

  @override
  Widget build(BuildContext context) {
    final fontSize = _fontSize;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(fontSize) * _lineHeight;
    int linesIn(double height) => max(1, (height / lineHeight).floor());
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget text(int lines) => Align(
          alignment: alignment,
          child: _NoteText(
            content: content,
            fontSize: fontSize,
            maxLines: lines,
          ),
        );
        final lines = linesIn(constraints.maxHeight);
        if (onReadArticle == null &&
            !_overflows(context, content, fontSize, lines, constraints)) {
          return text(lines);
        }
        // Lines are counted in the space the button leaves, at any text size.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) =>
                    text(linesIn(constraints.maxHeight)),
              ),
            ),
            _ReadMore(content: content, onReadArticle: onReadArticle),
          ],
        );
      },
    );
  }
}

/// [content] cut at [maxLines], with a button to read it all when it is
/// longer, or always when it opens an article.
class TruncatedText extends StatelessWidget {
  const TruncatedText({
    super.key,
    required this.content,
    required this.fontSize,
    required this.maxLines,
    this.onReadArticle,
  });

  final NoteContent content;
  final double fontSize;
  final int maxLines;
  final VoidCallback? onReadArticle;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _NoteText(content: content, fontSize: fontSize, maxLines: maxLines),
          if (onReadArticle != null ||
              _overflows(context, content, fontSize, maxLines, constraints))
            _ReadMore(content: content, onReadArticle: onReadArticle),
        ],
      ),
    );
  }
}

bool _overflows(
  BuildContext context,
  NoteContent content,
  double fontSize,
  int maxLines,
  BoxConstraints constraints,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: [?content.title, content.plainText].join('\n'),
      style: TextStyle(fontSize: fontSize, height: _lineHeight),
    ),
    maxLines: maxLines,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: constraints.maxWidth);
  final overflows = painter.didExceedMaxLines;
  painter.dispose();
  return overflows;
}

class _ReadMore extends StatelessWidget {
  const _ReadMore({required this.content, this.onReadArticle});

  final NoteContent content;
  final VoidCallback? onReadArticle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextButton(
      onPressed: onReadArticle ?? () => _showFullText(context, content),
      child: Text(onReadArticle == null ? l10n.readMore : l10n.readArticle),
    );
  }
}

void _showFullText(BuildContext context, NoteContent content) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      builder: (context, scrollController) => SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.all(24),
        child: _NoteText(content: content, fontSize: 18),
      ),
    ),
  );
}

class _NoteText extends StatefulWidget {
  const _NoteText({
    required this.content,
    required this.fontSize,
    this.maxLines,
  });

  final NoteContent content;
  final double fontSize;
  final int? maxLines;

  @override
  State<_NoteText> createState() => _NoteTextState();
}

class _NoteTextState extends State<_NoteText> {
  final _taps = <Uri, TapGestureRecognizer>{};

  TapGestureRecognizer _tap(Uri url) => _taps.putIfAbsent(
    url,
    () => TapGestureRecognizer()
      ..onTap = () => openExternally(
        context,
        url,
        AppLocalizations.of(context).linkOpenFailed,
      ),
  );

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _NoteText(:content, :fontSize, :maxLines) = widget;
    final style = TextStyle(
      fontSize: fontSize,
      height: _lineHeight,
      color: Colors.white,
      fontStyle: content.isHighlight ? FontStyle.italic : null,
    );
    final text = Text.rich(
      TextSpan(
        style: style,
        children: [
          if (content.title case final title?)
            TextSpan(
              text: '$title\n',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          for (final part in content.parts)
            switch (part) {
              PlainText(:final text) => TextSpan(text: text),
              final CustomEmoji emoji => _emojiSpan(context, emoji, style),
              WebLink(:final url, :final label) => TextSpan(
                text: label,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
                recognizer: _tap(url),
              ),
            },
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
    if (!content.isHighlight) return text;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 3,
          ),
        ),
      ),
      child: Padding(padding: const EdgeInsets.only(left: 12), child: text),
    );
  }
}

/// [emoji] drawn at the size of the text [style] sets.
InlineSpan _emojiSpan(
  BuildContext context,
  CustomEmoji emoji,
  TextStyle style,
) {
  final height = (style.fontSize ?? 14) * 1.2;
  return WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Image(
      image: ResizeImage(
        DiskImage(emoji.url),
        height: (height * MediaQuery.devicePixelRatioOf(context)).ceil(),
      ),
      height: height,
      semanticLabel: emoji.shortcode,
      errorBuilder: (_, _, _) => Text(':${emoji.shortcode}:', style: style),
    ),
  );
}

/// The name [profile] gives [pubkey], with its custom emoji drawn.
class AuthorName extends StatelessWidget {
  const AuthorName({
    super.key,
    required this.pubkey,
    required this.profile,
    this.style,
    this.maxLines = 1,
  });

  final String pubkey;
  final Profile? profile;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final emojis = profile?.emojis ?? const {};
    final name = profile?.name;
    final parts = name == null || emojis.isEmpty
        ? [PlainText(displayName(pubkey, profile))]
        : emojiParts(name, emojis);
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    return Text.rich(
      TextSpan(
        children: [
          for (final part in parts)
            switch (part) {
              PlainText(:final text) ||
              WebLink(label: final text) => TextSpan(text: text),
              final CustomEmoji emoji => _emojiSpan(context, emoji, style),
            },
        ],
      ),
      style: this.style,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Who wrote [item] and when, and what the viewer can do about it.
class AuthorRow extends StatelessWidget {
  const AuthorRow({
    super.key,
    required this.item,
    required this.viewer,
    this.onTap,
    this.onDismiss,
    this.onShared,
  });

  final FeedItem item;
  final Viewer viewer;

  /// Opens the author, when set.
  final ValueChanged<FeedItem>? onTap;

  /// Offered in the note's menu when set: the viewer is not interested.
  final ValueChanged<FeedItem>? onDismiss;

  final ValueChanged<FeedItem>? onShared;

  @override
  Widget build(BuildContext context) {
    final pubkey = item.event.pubkey;
    final profile = item.profile;
    final onTap = this.onTap;
    final who = Row(
      children: [
        AuthorAvatar(pubkey: pubkey, profile: profile),
        const SizedBox(width: 10),
        Flexible(
          child: AuthorName(
            pubkey: pubkey,
            profile: profile,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: onTap == null
                    ? who
                    : Semantics(
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTap(item),
                          child: who,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Text(
                _age(context, item.event.createdAt),
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
        NoteActions(
          item: item,
          viewer: viewer,
          onDismiss: onDismiss,
          onShared: onShared,
        ),
      ],
    );
  }
}

/// The picture of [pubkey], or the first letter of their name on a color of
/// their own.
class AuthorAvatar extends StatelessWidget {
  const AuthorAvatar({
    super.key,
    required this.pubkey,
    required this.profile,
    this.radius = 18,
  });

  final String pubkey;
  final Profile? profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final picture = Uri.tryParse(profile?.picture ?? '');
    final image = picture != null && picture.hasScheme
        ? avatarImage(context, picture, radius)
        : null;
    return CircleAvatar(
      radius: radius,
      backgroundColor: Color(StringColor.fromHex(pubkey).argb),
      foregroundImage: image,
      onForegroundImageError: image == null ? null : (_, _) {},
      child: Text(displayName(pubkey, profile).characters.first.toUpperCase()),
    );
  }
}

String _age(BuildContext context, int createdAt) {
  final l10n = AppLocalizations.of(context);
  final age = DateTime.now().difference(
    DateTime.fromMillisecondsSinceEpoch(createdAt * 1000),
  );
  return switch (ageIn(age)) {
    (AgeUnit.minutes, final count) => l10n.minutesAgo(count),
    (AgeUnit.hours, final count) => l10n.hoursAgo(count),
    (AgeUnit.days, final count) => l10n.daysAgo(count),
    (AgeUnit.months, final count) => l10n.monthsAgo(count),
    (AgeUnit.years, final count) => l10n.yearsAgo(count),
  };
}

class _MediaGallery extends StatefulWidget {
  const _MediaGallery({
    required this.media,
    required this.videos,
    required this.onImageTap,
    required this.onDoubleTap,
  });

  final List<Media> media;
  final VideoPool<MediaKitPlayer> videos;
  final ValueChanged<Uri> onImageTap;
  final VoidCallback onDoubleTap;

  @override
  State<_MediaGallery> createState() => _MediaGalleryState();
}

class _MediaGalleryState extends State<_MediaGallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    if (media.length == 1) {
      return _MediaView(
        media: media.first,
        videos: widget.videos,
        onImageTap: widget.onImageTap,
        onDoubleTap: widget.onDoubleTap,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: media.length,
          onPageChanged: (page) => setState(() => _page = page),
          itemBuilder: (context, index) => _MediaView(
            media: media[index],
            videos: widget.videos,
            onImageTap: widget.onImageTap,
            onDoubleTap: widget.onDoubleTap,
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    '${_page + 1}/${media.length}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A tap on an image or a YouTube video leaves the note, so it waits to tell
/// a tap from a double tap. A tap on a video pauses it at once.
class _MediaView extends StatelessWidget {
  const _MediaView({
    required this.media,
    required this.videos,
    required this.onImageTap,
    required this.onDoubleTap,
  });

  final Media media;
  final VideoPool<MediaKitPlayer> videos;
  final ValueChanged<Uri> onImageTap;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return switch (media.type) {
      MediaType.image => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onImageTap(media.url),
        onDoubleTap: onDoubleTap,
        child: Image(
          image: feedImage(context, media.url),
          fit: BoxFit.contain,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, _, _) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: Colors.white54,
              size: 48,
            ),
          ),
        ),
      ),
      MediaType.video => FeedVideo(
        media: media,
        pool: videos,
        onDoubleTap: onDoubleTap,
      ),
      MediaType.youTube => _YouTubeVideo(
        media: media,
        onDoubleTap: onDoubleTap,
      ),
    };
  }
}

/// YouTube plays in its own app; the feed shows its still.
class _YouTubeVideo extends StatefulWidget {
  const _YouTubeVideo({required this.media, required this.onDoubleTap});

  final Media media;
  final VoidCallback onDoubleTap;

  @override
  State<_YouTubeVideo> createState() => _YouTubeVideoState();
}

class _YouTubeVideoState extends State<_YouTubeVideo> {
  /// Null once YouTube has none of its stills.
  late Uri? _poster = widget.media.poster;
  ImageStream? _stream;
  ImageInfo? _still;
  late final _listener = ImageStreamListener(_onStill, onError: _onMissing);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_YouTubeVideo old) {
    super.didUpdateWidget(old);
    if (widget.media.poster == old.media.poster) return;
    _poster = widget.media.poster;
    _still?.dispose();
    _still = null;
    _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _still?.dispose();
    super.dispose();
  }

  void _resolve() {
    final poster = _poster;
    if (poster == null) return;
    final stream = feedImage(
      context,
      poster,
    ).resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _onStill(ImageInfo still, bool _) {
    setState(() {
      _still?.dispose();
      _still = still;
    });
  }

  void _onMissing(Object _, StackTrace? _) {
    if (!mounted) return;
    setState(
      () => _poster = switch (_poster) {
        final poster? => nextYouTubePoster(poster),
        null => null,
      },
    );
    _resolve();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final still = _still;
    const play = Icon(
      Icons.play_arrow_rounded,
      color: Colors.white,
      size: 72,
      shadows: [Shadow(blurRadius: 16)],
    );
    return Semantics(
      button: true,
      label: l10n.watchOnYouTube,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openExternally(context, widget.media.url, l10n.openFailed),
        onDoubleTap: widget.onDoubleTap,
        child: switch ((still, _poster)) {
          (final still?, _) => _StillWithBadge(still: still, play: play),
          (null, null) => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [play, _YouTubeBadge()],
            ),
          ),
          (null, _?) => const Center(child: play),
        },
      ),
    );
  }
}

/// [still] as large as it fits, with [play] in its middle and the badge in
/// its top corner, clear of the status bar.
class _StillWithBadge extends StatelessWidget {
  const _StillWithBadge({required this.still, required this.play});

  final ImageInfo still;
  final Widget play;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Offset.zero & constraints.biggest;
        final size = Size(
          still.image.width.toDouble(),
          still.image.height.toDouble(),
        );
        final drawn = Alignment.center.inscribe(
          applyBoxFit(BoxFit.contain, size, area.size).destination,
          area,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            RawImage(
              image: still.image,
              scale: still.scale,
              fit: BoxFit.contain,
            ),
            Center(child: play),
            Positioned(
              top: max(drawn.top, top) + 12,
              right: area.right - drawn.right + 12,
              child: const _YouTubeBadge(),
            ),
          ],
        );
      },
    );
  }
}

class _YouTubeBadge extends StatelessWidget {
  const _YouTubeBadge();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          'YouTube',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

Future<void> openExternally(
  BuildContext context,
  Uri url,
  String failed,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await launchUrl(
    url,
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
}
