import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/feed_screen.dart';
import 'package:lode/feed/likes.dart';
import 'package:lode/identity.dart';
import 'package:lode/settings.dart';
import 'package:lode/viewer.dart';

import 'support.dart';

void main() {
  late List<Uri> requests;
  late Settings settings;
  late FeedController controller;
  late Viewer viewer;
  late Likes likes;

  final notes = [
    noteBy(alice, 'First note'),
    noteBy('b' * 64, 'Second note'),
    noteBy('c' * 64, 'Third note'),
  ];

  setUp(() {
    requests = [];
    settings = Settings();
    final signer = newSigner();
    viewer = viewerForTests(signer: signer, settings: settings);
    likes = viewer.likes;
    controller = FeedController(
      api: LodeApi(
        server: Uri.parse('http://lode.test'),
        signer: signer,
        client: MockClient((request) async {
          requests.add(request.url);
          return http.Response(
            jsonEncode({
              'events': [for (final note in notes) note.toJson()],
              'profiles': {
                alice: profileOf(alice, {'name': 'Alice'}).toJson(),
              },
            }),
            200,
          );
        }),
      ),
      languages: const ['en'],
      settings: settings,
      moderation: viewer.moderation,
      metadataOf: (_) async => null,
    );
  });

  Future<void> showFeed(WidgetTester tester) => pumpLode(
    tester,
    FeedScreen(
      controller: controller,
      viewer: viewer,
      identity: Identity(newSigner()),
      authors: FakeAuthors(notes: [noteBy(alice, 'Older note by Alice')]),
    ),
  );

  testWidgets('sensitive content is asked for once the viewer allows it', (
    tester,
  ) async {
    await showFeed(tester);
    expect(richText('First note'), findsOneWidget);
    expect(requests.single.queryParameters, isNot(contains('sensitive')));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sensitive content'));
    await tester.pumpAndSettle();
    expect(settings.sensitive, isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await controller.loadMore();
    expect(requests.last.queryParameters['sensitive'], 'true');
  });

  testWidgets('the author of a note opens on a tap', (tester) async {
    await showFeed(tester);
    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();

    expect(find.text('Alice'), findsOneWidget);
    await tester.fling(find.text('Alice'), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();
    expect(richText('Older note by Alice'), findsOneWidget);

    controller.tracker.pause();
    expect(controller.tracker.pending.single.openedProfile, isTrue);
  });

  testWidgets('the third like suggests backing up the key, only once', (
    tester,
  ) async {
    await showFeed(tester);
    for (final note in notes) {
      await likes.like(note);
    }
    await tester.pumpAndSettle();
    expect(find.text('Keep your account'), findsOneWidget);
    expect(settings.backupOffered, isTrue);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await likes.like(noteBy('d' * 64, 'Fourth note'));
    await tester.pumpAndSettle();
    expect(find.text('Keep your account'), findsNothing);
  });

  testWidgets('a viewer who backed up their key is not asked to', (
    tester,
  ) async {
    settings.backedUp = true;
    await showFeed(tester);
    for (final note in notes) {
      await likes.like(note);
    }
    await tester.pumpAndSettle();
    expect(find.text('Keep your account'), findsNothing);
  });
}
