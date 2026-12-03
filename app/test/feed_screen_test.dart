import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/feed_screen.dart';
import 'package:lode/feed/likes.dart';

import 'support.dart';

void main() {
  late List<Uri> requests;
  late FeedController controller;
  late Likes likes;

  final notes = [
    noteBy(alice, 'First note'),
    noteBy('b' * 64, 'Second note'),
    noteBy('c' * 64, 'Third note'),
  ];

  setUp(() {
    requests = [];
    final signer = newSigner();
    likes = likesThatGoOut(signer);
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
    );
  });

  Future<void> showFeed(WidgetTester tester) => pumpLode(
    tester,
    FeedScreen(
      controller: controller,
      likes: likes,
      authors: FakeAuthors(notes: [noteBy(alice, 'Older note by Alice')]),
    ),
  );

  testWidgets('the author of a note opens on a tap', (tester) async {
    await showFeed(tester);
    await tapInNote(tester, find.text('Alice'));

    expect(find.text('Alice'), findsOneWidget);
    await tester.fling(find.text('Alice'), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();
    expect(richText('Older note by Alice'), findsOneWidget);
  });
}
