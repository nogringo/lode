import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/nostr/reactions.dart';

void main() {
  final viewer = 'b' * 64;

  test('a like points at the note and its author, and names its kind', () {
    final note = Nip01Event(pubkey: 'a' * 64, kind: 1, content: 'gm');
    final reaction = like(note, viewer);
    expect(reaction.kind, 7);
    expect(reaction.content, '+');
    expect(reaction.pubkey, viewer);
    expect(reaction.tags, [
      ['e', note.id, '', note.pubkey],
      ['p', note.pubkey],
      ['k', '1'],
    ]);
  });

  test('a like of an article also points at its address', () {
    final article = Nip01Event(
      pubkey: 'a' * 64,
      kind: 30023,
      content: '# Hi',
      tags: [
        ['d', 'on-ranking'],
      ],
    );
    expect(
      like(article, viewer).tags,
      contains(equals(['a', '30023:${'a' * 64}:on-ranking'])),
    );
  });

  test('taking a like back asks to delete that like', () {
    final reaction = like(
      Nip01Event(pubkey: 'a' * 64, kind: 1, content: 'gm'),
      viewer,
    );
    final deletion = unlike(reaction);
    expect(deletion.kind, 5);
    expect(deletion.pubkey, viewer);
    expect(deletion.tags, [
      ['e', reaction.id],
      ['k', '7'],
    ]);
  });
}
