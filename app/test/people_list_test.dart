import 'package:dostr_fetchers/dostr_fetchers.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/account/people_list.dart';

import 'support.dart';

void main() {
  final bob = 'b' * 64;
  final carol = 'c' * 64;
  final signer = newSigner();
  late List<Nip01Event> sent;
  late bool relaysAccept;

  setUp(() {
    sent = [];
    relaysAccept = true;
  });

  PeopleList follows(EventLookup Function() lookup) => PeopleList(
    kind: followListKind,
    signer: signer,
    lookUp: (kind, pubkey) async {
      expect((kind, pubkey), (followListKind, signer.publicKey));
      return lookup();
    },
    send: (event, {recipient}) async {
      sent.add(event);
      return relaysAccept;
    },
  );

  final existing = Nip01Event(
    pubkey: signer.publicKey,
    kind: followListKind,
    createdAt: 4102444800,
    tags: [
      ['p', bob, 'wss://bob.example', 'Bob'],
      ['t', 'bitcoin'],
    ],
    content: '{"wss://relay.example":{"read":true,"write":true}}',
  );

  test('a follow keeps everything the list held before', () async {
    final list = follows(() => EventFound(existing));
    expect(await list.add(carol), isTrue);

    final published = sent.single;
    expect(published.kind, followListKind);
    expect(published.tags, [
      ...existing.tags,
      ['p', carol],
    ]);
    expect(published.content, existing.content);
    expect(published.createdAt, greaterThan(existing.createdAt));
    expect(list.people, {bob, carol});
  });

  test('a first follow starts the list when there is none', () async {
    final list = follows(() => const EventNotFound());
    expect(await list.add(carol), isTrue);
    expect(sent.single.tags, [
      ['p', carol],
    ]);
  });

  test('nothing goes out while no relay says what the list holds', () async {
    final list = follows(() => const EventUnavailable('every relay timed out'));
    final adding = list.add(carol);
    expect(list.contains(carol), isTrue);
    expect(await adding, isFalse);
    expect(sent, isEmpty);
    expect(list.contains(carol), isFalse);
  });

  test('an unfollow drops every tag naming that person', () async {
    final list = follows(
      () => EventFound(
        existing.copyWith(
          tags: [
            ...existing.tags,
            ['p', bob],
          ],
        ),
      ),
    );
    expect(await list.remove(bob), isTrue);
    expect(sent.single.tags, [
      ['t', 'bitcoin'],
    ]);
    expect(list.contains(bob), isFalse);
  });

  test('changes made at once each build on the one before', () async {
    final list = follows(() => EventFound(existing));
    await Future.wait([list.add(carol), list.remove(bob)]);
    expect(sent.last.tags, [
      ['t', 'bitcoin'],
      ['p', carol],
    ]);
    expect(list.people, {carol});
  });

  test('a change no relay took goes back', () async {
    relaysAccept = false;
    final list = follows(() => EventFound(existing));
    expect(await list.add(carol), isFalse);
    expect(list.contains(carol), isFalse);
    relaysAccept = true;
    await list.add(carol);
    expect(sent.last.tags.last, ['p', carol]);
    expect(
      sent.last.tags.where((tag) => tag[0] == 'p').length,
      2,
      reason: 'the failed version never replaced the one the relays hold',
    );
  });
}
