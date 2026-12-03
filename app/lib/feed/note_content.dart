import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';

import '../nostr/emoji.dart';
import '../nostr/profile.dart';

enum MediaType { image, video, youTube }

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

  /// A still image of a video, from its `imeta` tag or YouTube.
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

/// A link that is not media, shown without its scheme.
class WebLink extends TextPart {
  const WebLink(this.url, this.label);
  final Uri url;
  final String label;
}

/// What a note shows on screen: its text without the media links, and the
/// media itself.
class NoteContent {
  const NoteContent({
    required this.parts,
    required this.media,
    this.title,
    this.isHighlight = false,
    this.isArticle = false,
  });

  final List<TextPart> parts;
  final List<Media> media;
  final String? title;
  final bool isHighlight;

  /// A NIP-23 article, whose text here is only its summary.
  final bool isArticle;

  String get plainText => parts
      .map(
        (part) => switch (part) {
          PlainText(:final text) => text,
          CustomEmoji(:final shortcode) => ':$shortcode:',
          WebLink(:final label) => label,
        },
      )
      .join();

  /// Mentions read as the names [mentioned] gives them, by pubkey.
  factory NoteContent.of(
    Nip01Event event, {
    Map<String, Profile> mentioned = const {},
  }) {
    final described = _imetaByUrl(event.tags);
    final media = <Media>[];
    final seen = <String>{};
    void add(Media item) {
      if (seen.add(item.url.toString())) media.add(item);
    }

    String text;
    if (event.kind == _articleKind) {
      text = switch (_tag(event.tags, 'summary')) {
        final summary? => _plainMarkdown(summary),
        null => _firstParagraphs(event.content),
      };
      final image = Uri.tryParse(_tag(event.tags, 'image') ?? '');
      if (image != null && image.hasScheme) {
        add(Media(url: image, type: MediaType.image));
      }
    } else {
      text = _plainNoteMarkup(event.content);
    }
    text = text.replaceAllMapped(_url, (match) {
      final raw = _trimTrailing(match[0]!);
      final item = described[raw] ?? _linkedMedia(Uri.tryParse(raw));
      if (item == null) return match[0]!;
      add(item);
      return match[0]!.substring(raw.length);
    });
    for (final item in described.values) {
      add(item);
    }
    final bridged = _bridgedMentions(event);
    final names = {
      ...mentioned,
      for (final MapEntry(key: shown, value: real) in bridged.entries)
        shown: ?mentioned[real],
    };
    text = shortReferences(text, names)
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return NoteContent(
      parts: _parts(text, customEmojis(event.tags)),
      media: media,
      title: _tag(event.tags, 'title'),
      isHighlight: event.kind == _highlightKind,
      isArticle: event.kind == _articleKind,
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

/// [text] with its profile references as names, or as short npubs when
/// [mentioned] has no name for them, and its event references left out
/// (NIP-21).
String shortReferences(
  String text, [
  Map<String, Profile> mentioned = const {},
]) => text
    .replaceAllMapped(_profileReference, (m) => _mention(m[1]!, mentioned))
    .replaceAll(_eventReference, '');

String _mention(String entity, Map<String, Profile> mentioned) {
  final pubkey = _pubkeyOf(entity);
  if (mentioned[pubkey]?.plainName case final name?) return '@$name';
  // An nprofile opens on its relay hints, the same for many people.
  final code = pubkey == null ? entity : Npub(pubkey).encode();
  return '@${code.substring(0, 12)}...';
}

/// The pubkeys [event] mentions (NIP-27).
Set<String> mentionedPubkeys(Nip01Event event) {
  final bridged = _bridgedMentions(event);
  return {
    for (final shown in _shownPubkeys(event.content)) bridged[shown] ?? shown,
  };
}

Set<String> _shownPubkeys(String text) => {
  for (final match in _profileReference.allMatches(text)) ?_pubkeyOf(match[1]!),
};

/// Mostr writes, for each person a bridged ActivityPub post mentions, a key
/// nobody signs with, then lists their real keys after those in `p` tags, in
/// the same order.
Map<String, String> _bridgedMentions(Nip01Event event) {
  final isBridged = event.tags.any(
    (tag) => tag.length > 2 && tag[0] == 'proxy' && tag[2] == 'activitypub',
  );
  if (!isBridged) return const {};
  final shown = _shownPubkeys(event.content).toList();
  final tagged = [
    for (final tag in event.tags)
      if (tag.length > 1 && tag[0] == 'p') tag[1],
  ];
  if (shown.isEmpty || tagged.length != 2 * shown.length) return const {};
  for (final (i, pubkey) in shown.indexed) {
    if (tagged[i] != pubkey) return const {};
  }
  return {
    for (final (i, pubkey) in shown.indexed) pubkey: tagged[shown.length + i],
  };
}

String? _pubkeyOf(String entity) => switch (Nip19Entity.tryDecode(entity)) {
  Npub(:final pubkey) || Nprofile(:final pubkey) => pubkey,
  _ => null,
};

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

Media? _linkedMedia(Uri? url) {
  if (url == null) return null;
  if (_typeOf(url) case final type?) return Media(url: url, type: type);
  if (_youTubeId(url) case final id?) {
    final still = url.pathSegments.firstOrNull == 'shorts'
        ? _youTubeStills.first
        : _youTubeStills[1];
    return Media(
      url: url,
      type: MediaType.youTube,
      poster: Uri.https('i.ytimg.com', '/vi/$id/$still'),
    );
  }
  return null;
}

// maxresdefault frames a Short in a 16:9 picture of its own; oar2 keeps it
// upright but exists for few other videos. Old videos lack maxresdefault.
const _youTubeStills = ['oar2.jpg', 'maxresdefault.jpg', 'hqdefault.jpg'];

/// The still to show when YouTube has no [poster], if it has another.
Uri? nextYouTubePoster(Uri poster) {
  final next = _youTubeStills.indexOf(poster.pathSegments.last) + 1;
  if (next == 0 || next == _youTubeStills.length) return null;
  return poster.resolve(_youTubeStills[next]);
}

String? _youTubeId(Uri url) {
  final id = switch (url.host.replaceFirst(_youTubeSubdomain, '')) {
    'youtu.be' => url.pathSegments.firstOrNull,
    'youtube.com' || 'youtube-nocookie.com' => switch (url.pathSegments) {
      ['watch'] => url.queryParameters['v'],
      ['shorts' || 'live' || 'embed', final id, ...] => id,
      _ => null,
    },
    _ => null,
  };
  return id != null && _youTubeIdPattern.hasMatch(id) ? id : null;
}

final _youTubeSubdomain = RegExp(r'^(?:www|m|music)\.');
final _youTubeIdPattern = RegExp(r'^[\w-]{11}$');

String _trimTrailing(String url) =>
    url.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');

String? _tag(List<List<String>> tags, String name) {
  for (final tag in tags) {
    if (tag.length > 1 && tag[0] == name && tag[1].isNotEmpty) return tag[1];
  }
  return null;
}

String _firstParagraphs(String markdown) => markdown
    .replaceAll(_codeBlock, '')
    .split(RegExp(r'\n\s*\n'))
    .map(_plainMarkdown)
    .where((paragraph) => paragraph.isNotEmpty)
    .take(2)
    .join('\n\n');

final _codeBlock = RegExp(r'```.*?(?:```|$)', dotAll: true);
// Headings repeat the title; rules and tables say nothing in an excerpt.
final _skippedLine = RegExp(
  r'^\s*(?:#{1,6}(?:\s|$)|([-*_])(?:\s*\1){2,}\s*$|\|.*\|\s*$)',
);
final _heading = RegExp(
  r'^#{1,6}[ \t]+(.*?)(?:[ \t]+#+)?[ \t]*$',
  multiLine: true,
);
final _quoteMarker = RegExp(r'^(?:\s*>)+\s?');
final _bulletMarker = RegExp(r'^(\s*)[-*+]\s+');
final _escaped = RegExp(r'\\([\\`*_{}\[\]()#+\-.!>|~])');
final _image = RegExp(r'!\[[^\]]*\]\(([^)\s]*)[^)]*\)');
final _link = RegExp(r'\[([^\]]*)\](?:\([^)]*\)|\[[^\]]*\])');
final _autolink = RegExp(r'<(https?://[^>\s]+)>');
final _lineBreakTag = RegExp(r'<br\s*/?>', caseSensitive: false);
final _htmlTag = RegExp(r'</?[a-zA-Z][^>]*>');
// Markers only count against a word, so "bulls**t", "2**10" or "*** a ***"
// stay.
final _code = RegExp(r'`([^`\n]+)`');
final _bold = RegExp(r'(?<![\w*])\*\*(?=[^\s*])(.+?)(?<=[^\s*])\*\*(?![\w*])');
final _articleMarkup = [
  _code,
  _bold,
  RegExp(r'(?<![\w_])__(?=[^\s_])(.+?)(?<=[^\s_])__(?![\w_])'),
  RegExp(r'(?<![\w~])~~(?=[^\s~])(.+?)(?<=[^\s~])~~(?![\w~])'),
  RegExp(r'(?<![*\w])\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?![*\w])'),
  RegExp(r'(?<!\w)_(?=[^\s_])(.+?)(?<=[^\s_])_(?!\w)'),
];
// &amp; goes last, so "&amp;lt;" stays "&lt;".
const _entities = {
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&nbsp;': ' ',
  '&amp;': '&',
};
// Escaped characters hide in the Private Use Area while the markup goes.
const _hidden = 0xE000;
final _hiddenCharacter = RegExp(
  '[${String.fromCharCode(_hidden)}-${String.fromCharCode(_hidden + 0x7F)}]',
);

/// The markup short notes use on purpose, rare as it is: bold, links, code
/// and headings. A single * or _ stays: in notes it is an emote or a kaomoji.
String _plainNoteMarkup(String text) =>
    _linksAsText(text)
        .replaceAllMapped(_heading, (m) => m[1]!)
        .replaceAllMapped(_code, (m) => m[1]!)
        .replaceAllMapped(_bold, (m) => m[1]!);

/// [markdown] (NIP-23) as the plain text of an excerpt.
String _plainMarkdown(String markdown) {
  final lines = markdown
      .replaceAllMapped(
        _escaped,
        (m) => String.fromCharCode(_hidden + m[1]!.codeUnitAt(0)),
      )
      .split('\n')
      .where((line) => !_skippedLine.hasMatch(line))
      .map(
        (line) => line
            .replaceFirst(_quoteMarker, '')
            .replaceFirstMapped(_bulletMarker, (m) => '${m[1]}• '),
      );
  var text = _linksAsText(lines.join('\n'))
      .replaceAll(_lineBreakTag, '\n')
      .replaceAll(_htmlTag, '');
  for (final markup in _articleMarkup) {
    text = text.replaceAllMapped(markup, (m) => m[1]!);
  }
  for (final MapEntry(key: entity, value: character) in _entities.entries) {
    text = text.replaceAll(entity, character);
  }
  return text
      .replaceAllMapped(
        _hiddenCharacter,
        (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - _hidden),
      )
      .trim();
}

/// Links keep their text. An image keeps its url, which becomes media, unless
/// nothing in it says it is an image.
String _linksAsText(String text) => text
    .replaceAllMapped(
      _image,
      (m) => switch (Uri.tryParse(m[1]!)) {
        final url? when _typeOf(url) != null => m[1]!,
        _ => '',
      },
    )
    .replaceAllMapped(_link, (m) => m[1]!)
    .replaceAllMapped(_autolink, (m) => m[1]!);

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

List<TextPart> _parts(String text, Map<String, Uri> emojis) {
  final parts = <TextPart>[];
  var start = 0;
  for (final match in _url.allMatches(text)) {
    final raw = _trimTrailing(match[0]!);
    final url = Uri.tryParse(raw);
    if (url == null || url.host.isEmpty) continue;
    parts.addAll(emojiParts(text.substring(start, match.start), emojis));
    parts.add(WebLink(url, _linkLabel(raw)));
    start = match.start + raw.length;
  }
  parts.addAll(emojiParts(text.substring(start), emojis));
  return parts;
}

const _linkLabelLength = 40;

String _linkLabel(String url) {
  final label = url
      .replaceFirst(RegExp(r'^https?://(?:www\.)?', caseSensitive: false), '')
      .replaceFirst(RegExp(r'/$'), '');
  final characters = label.runes;
  if (characters.length <= _linkLabelLength) return label;
  return '${String.fromCharCodes(characters.take(_linkLabelLength))}...';
}

/// [text] cut around the shortcodes [emojis] has an image for.
List<TextPart> emojiParts(String text, Map<String, Uri> emojis) {
  final parts = <TextPart>[];
  var start = 0;
  for (final match in emojiShortcode.allMatches(text)) {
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
