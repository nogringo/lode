import 'package:dostr_nip01/dostr_nip01.dart';

/// The kinds the feed server serves.
const contentKinds = [1, 20, 21, 22, 9802, 30023, 34235, 34236];

/// Whether [note] answers another one (NIP-10): marked `e` tags first, then
/// the deprecated positional scheme, as the feed server reads them.
bool isReply(Nip01Event note) {
  if (note.kind != 1) return false;
  final references = [
    for (final tag in note.tags)
      if (tag.length > 1 && tag[0] == 'e' && _hex64.hasMatch(tag[1])) tag,
  ];
  if (references.any((tag) => tag.length > 3 && _markers.contains(tag[3]))) {
    return true;
  }
  return references.any((tag) => tag.length < 4 || tag[3].isEmpty);
}

final _hex64 = RegExp(r'^[0-9a-f]{64}$');
const _markers = {'root', 'reply'};

/// Whether [note] is marked sensitive, by the feed server's rule: a content
/// warning (NIP-36, or a NIP-32 label), an adult topic, the 🔞 sign, or media
/// flagged sensitive.
bool isMarkedSensitive(Nip01Event note) {
  for (final tag in note.tags) {
    if (tag.isNotEmpty && tag[0] == 'content-warning') return true;
    if (tag.length > 1 && tag[0] == 'L' && tag[1] == 'content-warning') {
      return true;
    }
    if (tag.length > 1 &&
        tag[0] == 't' &&
        _adultTopics.contains(tag[1].toLowerCase())) {
      return true;
    }
  }
  return _sensitiveText.hasMatch(note.content);
}

const _adultTopics = {'nsfw', 'porn', 'nude', 'nudity', 'lewd', 'r18'};
final _sensitiveText = RegExp(
  r'#(nsfw|porn|nude|nudity|lewd|r18)\b|:nsfw:|🔞|sensitive=true',
  caseSensitive: false,
);
