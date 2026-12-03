import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/nostr/profile.dart';
import 'package:lode/profile/author_controller.dart';

final author = 'a' * 64;

Nip01Event event(
  String content, {
  int kind = 1,
  List<List<String>> tags = const [],
}) => Nip01Event(pubkey: author, kind: kind, tags: tags, content: content);

class FakeSource implements AuthorSource {
  FakeSource({this.metadata, this.notes = const [], this.nip05Valid = true});

  final Nip01Event? metadata;
  final List<Nip01Event> notes;
  final bool nip05Valid;

  @override
  Future<Nip01Event?> metadataOf(String pubkey) async => metadata;

  @override
  Future<List<Nip01Event>> notesOf(String pubkey) async => notes;

  @override
  Future<bool> verifyNip05(String address, String pubkey) async => nip05Valid;
}

void main() {
  final notes = [
    event('A note of their own'),
    event(
      'A reply',
      tags: [
        ['e', 'b' * 64, '', 'reply'],
      ],
    ),
    event('Late #nsfw art'),
    event('nostr:${Note('c' * 64).encode()}'),
  ];

  test('the profile shows their own notes, not their replies', () async {
    final controller = AuthorController(
      pubkey: author,
      source: FakeSource(notes: notes),
    );
    await controller.load();
    expect(
      [for (final item in controller.notes) item.event.content],
      ['A note of their own'],
    );
    expect(controller.loading, isFalse);
  });

  test('sensitive notes show only to who asked for them', () async {
    final controller = AuthorController(
      pubkey: author,
      source: FakeSource(notes: notes),
      showSensitive: true,
    );
    await controller.load();
    expect(controller.notes, hasLength(2));
  });

  test("the author's relays have the last word on their profile", () async {
    final controller = AuthorController(
      pubkey: author,
      profile: const Profile(name: 'From the feed'),
      source: FakeSource(
        metadata: event(
          jsonEncode({'name': 'From relays', 'nip05': 'me@good.example'}),
          kind: 0,
        ),
        notes: notes.take(1).toList(),
      ),
    );
    await controller.load();
    expect(controller.profile?.name, 'From relays');
    expect(controller.nip05Verified, isTrue);
    expect(controller.notes.single.profile?.name, 'From relays');
  });

  test('an unverified address does not show as verified', () async {
    final controller = AuthorController(
      pubkey: author,
      source: FakeSource(
        metadata: event(jsonEncode({'nip05': 'me@bad.example'}), kind: 0),
        nip05Valid: false,
      ),
    );
    await controller.load();
    expect(controller.nip05Verified, isFalse);
  });
}
