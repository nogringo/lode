import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/note_view.dart';
import 'package:lode/feed/video_pool.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  final article = noteBy(
    alice,
    '# Part one\n\nThe whole **story**, well past the summary.',
    kind: 30023,
    tags: [
      ['d', 'deep-dive'],
      ['title', 'Deep dive'],
      ['summary', 'A short summary.'],
    ],
  );

  Future<void> showNote(WidgetTester tester, FeedItem item) => pumpLode(
    tester,
    Scaffold(
      body: NoteView(
        item: item,
        videos: VideoPool<MediaKitPlayer>(MediaKitPlayer.new),
        viewer: viewerForTests(),
      ),
    ),
  );

  testWidgets('an article in the feed opens in full', (tester) async {
    await showNote(tester, FeedItem(article, null));
    expect(richText('A short summary.'), findsOneWidget);
    expect(richText('well past the summary'), findsNothing);

    await tester.tap(find.text('Read the article'));
    await tester.pumpAndSettle();

    expect(find.text('Deep dive'), findsOneWidget);
    expect(richText('Part one'), findsOneWidget);
    expect(richText('The whole story, well past the summary.'), findsOneWidget);
  });

  testWidgets('a short note has no article to open', (tester) async {
    await showNote(tester, FeedItem(noteBy(alice, 'gm'), null));
    expect(find.text('Read the article'), findsNothing);
  });
}
