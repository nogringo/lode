import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/likes.dart';

void main() {
  final note = Nip01Event(pubkey: 'a' * 64, kind: 1, content: 'gm');
  late List<(Nip01Event, String?)> sent;
  late bool relaysAccept;
  late Likes likes;

  setUp(() {
    sent = [];
    relaysAccept = true;
    likes = Likes(
      signer: Bip340Signer(Bip340.generateKeyPair().privateKey),
      send: (event, {recipient}) async {
        sent.add((event, recipient));
        return relaysAccept;
      },
    );
  });

  test('a like shows at once and goes to the author', () async {
    final sending = likes.like(note);
    expect(likes.isLiked(note.id), isTrue);
    expect(await sending, isTrue);
    final (reaction, recipient) = sent.single;
    expect(reaction.kind, 7);
    expect(recipient, note.pubkey);
  });

  test('a like that no relay took is taken back', () async {
    relaysAccept = false;
    expect(await likes.like(note), isFalse);
    expect(likes.isLiked(note.id), isFalse);
  });

  test('unliking deletes the like that was sent', () async {
    await likes.like(note);
    expect(await likes.toggle(note), isTrue);
    expect(likes.isLiked(note.id), isFalse);
    final (deletion, _) = sent.last;
    expect(deletion.kind, 5);
    expect(deletion.tags.first, ['e', sent.first.$1.id]);
  });

  test('a deletion that no relay took leaves the like in place', () async {
    await likes.like(note);
    relaysAccept = false;
    expect(await likes.unlike(note), isFalse);
    expect(likes.isLiked(note.id), isTrue);
  });

  test('taps while a like is on its way send nothing more', () async {
    final pending = Completer<bool>();
    likes = Likes(
      signer: Bip340Signer(Bip340.generateKeyPair().privateKey),
      send: (event, {recipient}) {
        sent.add((event, recipient));
        return pending.future;
      },
    );
    final first = likes.like(note);
    await Future<void>.delayed(Duration.zero);
    await likes.toggle(note);
    await likes.like(note);
    pending.complete(true);
    await first;
    expect(sent, hasLength(1));
    expect(likes.isLiked(note.id), isTrue);
  });
}
