import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/likes.dart';
import 'package:lode/main.dart';
import 'package:material_ui/material_ui.dart';

final alice = 'a' * 64;

Nip01Event noteBy(
  String pubkey,
  String content, {
  int kind = 1,
  List<List<String>> tags = const [],
}) => Nip01Event(pubkey: pubkey, kind: kind, tags: tags, content: content);

Bip340Signer newSigner() => Bip340Signer(Bip340.generateKeyPair().privateKey);

Likes likesThatGoOut([Bip340Signer? signer]) =>
    Likes(signer: signer ?? newSigner(), send: (_, {recipient}) async => true);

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
