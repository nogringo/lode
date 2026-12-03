import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/account/people_list.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/image_viewer.dart';
import 'package:lode/feed/note_actions.dart';
import 'package:lode/feed/note_view.dart';
import 'package:lode/feed/video_pool.dart';
import 'package:lode/nostr/profile.dart';
import 'package:lode/nostr/reactions.dart';
import 'package:lode/nostr/reports.dart';
import 'package:lode/viewer.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late List<Nip01Event> sent;
  late List<FeedItem> dismissed;

  setUp(() {
    sent = [];
    dismissed = [];
  });

  // Made inside each test, so that its futures run in the test's zone.
  Viewer online() => viewerForTests(
    send: (event, {recipient}) async {
      sent.add(event);
      return true;
    },
  );

  Future<void> showNote(
    WidgetTester tester,
    Nip01Event note, {
    Viewer? viewer,
  }) => pumpLode(
    tester,
    Scaffold(
      body: NoteView(
        item: FeedItem(note, const Profile(name: 'Alice')),
        videos: VideoPool<MediaKitPlayer>(MediaKitPlayer.new),
        viewer: viewer ?? online(),
        onDismiss: dismissed.add,
      ),
    ),
  );

  Future<void> choose(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  testWidgets('a note the viewer is not interested in leaves the feed', (
    tester,
  ) async {
    final note = noteBy(alice, 'Yet another price chart');
    await showNote(tester, note);
    await choose(tester, 'Not interested');
    expect(dismissed.single.event, note);
  });

  testWidgets('a report hides the note, then the author can be blocked', (
    tester,
  ) async {
    final note = noteBy(alice, 'Claim your free sats');
    await showNote(tester, note);
    await choose(tester, 'Report');
    await tester.tap(find.text('Spam or scam'));
    await tester.pumpAndSettle();

    expect(sent.single.kind, reportKind);
    expect(sent.single.tags.first, ['e', note.id, 'spam']);
    expect(find.text('Thanks. This note is reported and hidden.'), findsOne);
    expect(richText('Claim your free sats'), findsNothing);

    await tester.tap(find.text('Block Alice'));
    await tester.pumpAndSettle();
    expect(sent.last.kind, muteListKind);
    expect(find.text("You won't see Alice anymore."), findsOne);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(sent.last.tags, isEmpty);
    expect(richText('Claim your free sats'), findsNothing);
    expect(find.text('Thanks. This note is reported and hidden.'), findsOne);
  });

  testWidgets('a note with no relay to take the block shows again', (
    tester,
  ) async {
    await showNote(
      tester,
      noteBy(alice, 'Still here'),
      viewer: viewerForTests(send: (_, {recipient}) async => false),
    );
    await choose(tester, 'Block Alice');
    expect(richText('Still here'), findsOne);
    expect(find.text("Couldn't reach Nostr. Try again."), findsOne);
  });

  Future<void> doubleTap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a double tap likes a note, and its buttons answer at once', (
    tester,
  ) async {
    final viewer = online();
    await showNote(tester, noteBy(alice, 'Worth a like'), viewer: viewer);
    await doubleTap(tester, richText('Worth a like'));
    expect(sent.single.kind, reactionKind);

    await tester.tap(find.byTooltip('Like'));
    await tester.pump();
    expect(viewer.likes.isLiked(sent.first.tags.first[1]), isFalse);
  });

  testWidgets('a double tap on an image likes it without opening it', (
    tester,
  ) async {
    await showNote(
      tester,
      noteBy(alice, 'Sunset https://cdn.example/sunset.jpg'),
    );
    await doubleTap(tester, find.byType(Image).first);
    expect(find.byType(ImageViewer), findsNothing);
    expect(sent.single.kind, reactionKind);
  });

  testWidgets('an image opens full screen, and a swipe down closes it', (
    tester,
  ) async {
    await showNote(
      tester,
      noteBy(alice, 'Sunset https://cdn.example/sunset.jpg'),
    );
    await tapMedia(tester, find.byType(Image).first);
    expect(find.byType(ImageViewer), findsOne);

    await tester.fling(find.byType(ImageViewer), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
  });

  testWidgets('a zoomed image moves under the finger instead of closing', (
    tester,
  ) async {
    await pumpLode(
      tester,
      ImageViewer(images: [Uri.parse('https://cdn.example/map.png')]),
    );
    final image = find.byType(InteractiveViewer);
    await tester.tap(image);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(image);
    await tester.pumpAndSettle();

    await tester.fling(image, const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsOne);
  });

  test('a shared note links to a page any browser opens', () {
    final note = noteBy(alice, 'gm');
    final link = noteLink(note);
    expect(link.host, 'njump.me');
    final nevent = Nip19Entity.tryDecode(link.path.substring(1));
    expect(nevent, isA<Nevent>().having((e) => e.eventId, 'eventId', note.id));

    final article = noteBy(
      alice,
      '# Long read',
      kind: 30023,
      tags: [
        ['d', 'long-read'],
      ],
    );
    final naddr = Nip19Entity.tryDecode(noteLink(article).path.substring(1));
    expect(
      naddr,
      isA<Naddr>().having((e) => e.identifier, 'identifier', 'long-read'),
    );
  });
}
