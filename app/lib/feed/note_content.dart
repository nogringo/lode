import 'package:dostr_nip01/dostr_nip01.dart';

enum MediaType { image, video }

class Media {
  const Media({
    required this.url,
    required this.type,
    this.aspectRatio,
    this.poster,
  });

  final Uri url;
  final MediaType type;
  final double? aspectRatio;

  /// A still image of a video, from its `imeta` tag.
  final Uri? poster;
}

sealed class TextPart {
  const TextPart();
}

class PlainText extends TextPart {
  const PlainText(this.text);
  final String text;
}

/// A NIP-30 custom emoji, drawn from its image.
class CustomEmoji extends TextPart {
  const CustomEmoji(this.shortcode, this.url);
  final String shortcode;
  final Uri url;
}

/// What a note shows on screen: its text without the media links, and the
/// media itself.
class NoteContent {
  const NoteContent({
    required this.parts,
    required this.media,
    this.title,
    this.isHighlight = false,
  });

  final List<TextPart> parts;
  final List<Media> media;
  final String? title;
  final bool isHighlight;

  String get plainText => parts
      .map(
        (part) => switch (part) {
          PlainText(:final text) => text,
          CustomEmoji(:final shortcode) => ':$shortcode:',
        },
      )
      .join();

  factory NoteContent.of(Nip01Event event) {
    final described = _imetaByUrl(event.tags);
    final media = <Media>[];
    final seen = <String>{};
    void add(Media item) {
      if (seen.add(item.url.toString())) media.add(item);
    }

    var text = event.content;
    if (event.kind == _articleKind) {
      text = _tag(event.tags, 'summary') ?? _firstParagraphs(event.content);
      final image = Uri.tryParse(_tag(event.tags, 'image') ?? '');
      if (image != null && image.hasScheme) {
        add(Media(url: image, type: MediaType.image));
      }
    }
    text = text.replaceAllMapped(_url, (match) {
      final raw = _trimTrailing(match[0]!);
      final url = Uri.tryParse(raw);
      final type = url == null ? null : described[raw]?.type ?? _typeOf(url);
      if (url == null || type == null) return match[0]!;
      add(described[raw] ?? Media(url: url, type: type));
      return match[0]!.substring(raw.length);
    });
    for (final item in described.values) {
      add(item);
    }
    text = text
        .replaceAllMapped(
          _profileReference,
          (m) => '@${m[1]!.substring(0, 12)}...',
        )
        .replaceAll(_eventReference, '')
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return NoteContent(
      parts: _parts(text, _emojis(event.tags)),
      media: media,
      title: _tag(event.tags, 'title'),
      isHighlight: event.kind == _highlightKind,
    );
  }
}

const _articleKind = 30023;
const _highlightKind = 9802;

final _url = RegExp(r'''https?://[^\s<>"'`]+''');
final _profileReference = RegExp(
  r'nostr:((?:npub1|nprofile1)[02-9ac-hj-np-z]+)',
);
// Quoted notes come later; until then their reference is noise.
final _eventReference = RegExp(
  r'nostr:(?:note1|nevent1|naddr1)[02-9ac-hj-np-z]+',
);
final _shortcode = RegExp(r':([A-Za-z0-9_+-]+):');

const _imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'avif', 'heic'};
const _videoExtensions = {'mp4', 'mov', 'webm', 'm3u8', 'm4v'};

MediaType? _typeOf(Uri url, [String? mime]) {
  if (mime != null) {
    if (mime.startsWith('image/')) return MediaType.image;
    if (mime.startsWith('video/') || mime.contains('mpegurl')) {
      return MediaType.video;
    }
  }
  final path = url.path.toLowerCase();
  final dot = path.lastIndexOf('.');
  if (dot < 0) return null;
  final extension = path.substring(dot + 1);
  if (_imageExtensions.contains(extension)) return MediaType.image;
  if (_videoExtensions.contains(extension)) return MediaType.video;
  return null;
}

String _trimTrailing(String url) =>
    url.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');

String? _tag(List<List<String>> tags, String name) {
  for (final tag in tags) {
    if (tag.length > 1 && tag[0] == name && tag[1].isNotEmpty) return tag[1];
  }
  return null;
}

String _firstParagraphs(String markdown) {
  final paragraphs = markdown
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty && !p.startsWith('#') && !p.startsWith('!['));
  return paragraphs.take(2).join('\n\n');
}

/// NIP-92 `imeta` tags, by url: `["imeta", "url https://...", "m image/jpeg", "dim 1080x1920"]`.
Map<String, Media> _imetaByUrl(List<List<String>> tags) {
  final media = <String, Media>{};
  for (final tag in tags) {
    if (tag.isEmpty || tag[0] != 'imeta') continue;
    final fields = <String, String>{};
    for (final field in tag.skip(1)) {
      final space = field.indexOf(' ');
      if (space > 0) {
        fields.putIfAbsent(
          field.substring(0, space),
          () => field.substring(space + 1),
        );
      }
    }
    final url = Uri.tryParse(fields['url'] ?? '');
    if (url == null || !url.hasScheme) continue;
    final type = _typeOf(url, fields['m']);
    if (type == null) continue;
    media[fields['url']!] = Media(
      url: url,
      type: type,
      aspectRatio: _aspectRatio(fields['dim']),
      poster: switch (Uri.tryParse(fields['image'] ?? '')) {
        final poster? when poster.hasScheme => poster,
        _ => null,
      },
    );
  }
  return media;
}

double? _aspectRatio(String? dim) {
  final sides = dim?.split('x');
  if (sides == null || sides.length != 2) return null;
  final width = double.tryParse(sides[0]);
  final height = double.tryParse(sides[1]);
  if (width == null || height == null || width <= 0 || height <= 0) return null;
  return width / height;
}

Map<String, Uri> _emojis(List<List<String>> tags) => {
  for (final tag in tags)
    if (tag.length > 2 && tag[0] == 'emoji')
      if (Uri.tryParse(tag[2]) case final url? when url.hasScheme) tag[1]: url,
};

List<TextPart> _parts(String text, Map<String, Uri> emojis) {
  if (emojis.isEmpty) return text.isEmpty ? [] : [PlainText(text)];
  final parts = <TextPart>[];
  var start = 0;
  for (final match in _shortcode.allMatches(text)) {
    final url = emojis[match[1]];
    if (url == null) continue;
    if (match.start > start) {
      parts.add(PlainText(text.substring(start, match.start)));
    }
    parts.add(CustomEmoji(match[1]!, url));
    start = match.end;
  }
  if (start < text.length) parts.add(PlainText(text.substring(start)));
  return parts;
}
