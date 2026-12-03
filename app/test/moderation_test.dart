import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lode/account/people_list.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/moderation.dart';
import 'package:lode/nostr/reports.dart';
import 'package:lode/settings.dart';
import 'package:lode/viewer.dart';

import 'support.dart';

void main() {
  final bob = 'b' * 64;
  final carol = 'c' * 64;
  final notes = [
    noteBy(bob, 'Bob, first'),
    noteBy(alice, 'Alice, first'),
    noteBy(carol, 'Carol'),
    noteBy(alice, 'Alice, again'),
  ];
  late List<Nip01Event> sent;
  late List<Map<String, dynamic>> viewBatches;
  late Viewer viewer;
  late FeedController feed;

  setUp(() async {
    sent = [];
    viewBatches = [];
    viewer = viewerForTests(
      send: (event, {recipient}) async {
        sent.add(event);
        return true;
      },
    );
    feed = FeedController(
      api: LodeApi(
        server: Uri.parse('http://lode.test'),
        signer: newSigner(),
        client: MockClient((request) async {
          if (request.url.path == '/views') {
            viewBatches.add(jsonDecode(request.body) as Map<String, dynamic>);
            return http.Response('', 204);
          }
          return http.Response(
            jsonEncode({
              'events': [for (final note in notes) note.toJson()],
              'profiles': {},
            }),
            200,
          );
        }),
      ),
      languages: const [],
      settings: Settings(),
      moderation: viewer.moderation,
      metadataOf: (_) async => null,
    );
    await feed.loadMore();
  });

  List<String> texts() => [for (final item in feed.items) item.event.content];

  test('a dismissed note hides, and its view tells the server', () async {
    feed.dismiss(feed.items.first);

    expect(viewer.moderation.hidden(notes.first), Hidden.dismissed);
    expect(feed.tracker.showing, isFalse);
    await feed.onHidden();
    final view = (viewBatches.single['views'] as List).single;
    expect(view['id'], notes.first.id);
    expect(view['dismissed'], isTrue);
  });

  test(
    'blocking an author hides their note on screen and drops those ahead',
    () async {
      feed.onPageShown(1);
      expect(await viewer.moderation.blocked.add(alice), isTrue);

      expect(texts(), ['Bob, first', 'Alice, first', 'Carol']);
      expect(viewer.moderation.hidden(notes[1]), Hidden.authorBlocked);
      expect(feed.tracker.showing, isFalse);
      expect(sent.single.kind, muteListKind);
      expect(sent.single.tags, [
        ['p', alice],
      ]);
    },
  );

  test('a blocked author never comes back with the next pages', () async {
    await viewer.moderation.blocked.add(alice);
    notes.add(noteBy(alice, 'Alice, later'));
    addTearDown(notes.removeLast);
    await feed.loadMore();
    expect(texts().where((text) => text.startsWith('Alice')), isEmpty);
  });

  test('a report names the note, its author and the reason', () async {
    expect(await viewer.moderation.report(notes[2], ReportReason.spam), isTrue);
    final report = sent.single;
    expect(report.kind, reportKind);
    expect(report.tags, [
      ['e', notes[2].id, 'spam'],
      ['p', carol],
    ]);
    expect(viewer.moderation.hidden(notes[2]), Hidden.reported);
  });

  test('a report that reached no relay shows the note again', () async {
    final offline = viewerForTests(send: (_, {recipient}) async => false);
    expect(
      await offline.moderation.report(notes[2], ReportReason.other),
      isFalse,
    );
    expect(offline.moderation.hidden(notes[2]), isNull);
  });
}
