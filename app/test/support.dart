import 'dart:convert';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/likes.dart';
import 'package:lode/main.dart';
import 'package:lode/profile/author_controller.dart';
import 'package:material_ui/material_ui.dart';

final alice = 'a' * 64;

Nip01Event noteBy(
  String pubkey,
  String content, {
  int kind = 1,
  List<List<String>> tags = const [],
}) => Nip01Event(pubkey: pubkey, kind: kind, tags: tags, content: content);

Nip01Event profileOf(String pubkey, Map<String, String> fields) =>
    noteBy(pubkey, jsonEncode(fields), kind: 0);

Bip340Signer newSigner() => Bip340Signer(Bip340.generateKeyPair().privateKey);

Likes likesThatGoOut([Bip340Signer? signer]) =>
    Likes(signer: signer ?? newSigner(), send: (_, {recipient}) async => true);

class FakeAuthors implements AuthorSource {
  FakeAuthors({this.metadata, this.notes = const []});

  final Nip01Event? metadata;
  final List<Nip01Event> notes;

  @override
  Future<Nip01Event?> metadataOf(String pubkey) async => metadata;

  @override
  Future<List<Nip01Event>> notesOf(String pubkey) async => notes;

  @override
  Future<bool> verifyNip05(String address, String pubkey) async => true;
}

Future<void> pumpLode(WidgetTester tester, Widget home) async {
  await tester.pumpWidget(LodeMaterialApp(home: home));
  await tester.pumpAndSettle();
}

/// Taps inside a note, which first waits to tell a tap from a double tap.
Future<void> tapInNote(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Finder richText(String text) => find.textContaining(text, findRichText: true);
