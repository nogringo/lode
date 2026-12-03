import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/note_view.dart';
import 'package:lode/feed/video_pool.dart';
import 'package:lode/l10n/app_localizations.dart';
import 'package:lode/nostr/profile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Future<void> showNote(
  WidgetTester tester,
  String text, {
  double textScale = 1,
  Size screen = const Size(400, 800),
}) async {
  tester.view
    ..physicalSize = screen
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final note = Nip01Event(pubkey: 'a' * 64, kind: 1, content: text);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: NoteView(
          item: FeedItem(note, null),
          videos: VideoPool<MediaKitPlayer>(MediaKitPlayer.new),
          viewer: viewerForTests(),
        ),
      ),
    ),
  );
}

void main() {
  final longText = List.filled(300, 'word').join(' ');

  for (final textScale in [1.0, 1.3, 2.0]) {
    testWidgets('a long note fits the screen at text scale $textScale', (
      tester,
    ) async {
      for (var height = 600.0; height <= 900; height += 7) {
        await showNote(
          tester,
          longText,
          textScale: textScale,
          screen: Size(400, height),
        );
        expect(tester.takeException(), isNull, reason: 'screen $height high');
        final readMore = tester.getRect(find.text('Read more'));
        expect(readMore.bottom, lessThanOrEqualTo(height));
      }
    });
  }

  testWidgets('a short note has nothing more to read', (tester) async {
    await showNote(tester, 'gm', textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Read more'), findsNothing);
  });

  testWidgets('a name draws its custom emoji', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AuthorName(
          pubkey: 'a' * 64,
          profile: Profile(
            name: '8Bit :linux:',
            emojis: {'linux': Uri.parse('https://emoji.example/linux.png')},
          ),
        ),
      ),
    );
    expect(richText('8Bit'), findsOne);
    expect(richText(':linux:'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is Image && w.semanticLabel == 'linux'),
      findsOne,
    );
  });
}
