import 'package:dostr_nip01/dostr_nip01.dart';

const reactionKind = 7;
const deletionKind = 5;

/// A NIP-25 like of [note] by [pubkey].
Nip01Event like(Nip01Event note, String pubkey) => Nip01Event(
  pubkey: pubkey,
  kind: reactionKind,
  tags: [
    ['e', note.id, '', note.pubkey],
    ['p', note.pubkey],
    if (EventKindClassification.isAddressableKind(note.kind))
      ['a', '${note.kind}:${note.pubkey}:${_dTag(note)}'],
    ['k', '${note.kind}'],
  ],
  content: '+',
);

/// A NIP-09 request to delete [reaction], a like of the viewer's own.
Nip01Event unlike(Nip01Event reaction) => Nip01Event(
  pubkey: reaction.pubkey,
  kind: deletionKind,
  tags: [
    ['e', reaction.id],
    ['k', '$reactionKind'],
  ],
  content: '',
);

String _dTag(Nip01Event note) {
  for (final tag in note.tags) {
    if (tag.length > 1 && tag[0] == 'd') return tag[1];
  }
  return '';
}
