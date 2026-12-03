/// NIP-30 custom emoji: a `:shortcode:` in text, drawn from the image an
/// `emoji` tag gives it.
library;

final emojiShortcode = RegExp(r':([A-Za-z0-9_+-]+):');

/// The image each `emoji` tag in [tags] gives its shortcode.
Map<String, Uri> customEmojis(List<List<String>> tags) => {
  for (final tag in tags)
    if (tag.length > 2 && tag[0] == 'emoji')
      if (Uri.tryParse(tag[2]) case final url? when url.hasScheme) tag[1]: url,
};

/// [text] without the shortcodes [emojis] has an image for.
String withoutEmojis(String text, Map<String, Uri> emojis) => text
    .replaceAllMapped(
      emojiShortcode,
      (m) => emojis.containsKey(m[1]) ? '' : m[0]!,
    )
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();
