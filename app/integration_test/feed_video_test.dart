import 'dart:convert';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/feed/feed_screen.dart';
import 'package:lode/feed/likes.dart';
import 'package:lode/identity.dart';
import 'package:lode/main.dart';
import 'package:lode/nostr/nostr_client.dart';
import 'package:lode/settings.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

// A public clip from a Nostr note; the test needs the network.
const clip =
    'https://video.nostr.build/f5c558c009b1c4d2bc42076eae907e87a7eee440d7f71480a089a1bca29c8442.mp4';

Map<String, dynamic> note(String content) =>
    Nip01Event(pubkey: 'a' * 64, kind: 1, content: content).toJson();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  testWidgets('a video note plays as soon as it is on screen', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path != '/feed') return http.Response('', 204);
      final page = {
        'events': [note('Morning ride $clip'), note('A plain text note')],
        'profiles': {},
      };
      return http.Response(jsonEncode(page), 200);
    });
    final signer = Bip340Signer(Bip340.generateKeyPair().privateKey);
    final api = LodeApi(
      server: Uri.parse('http://lode.test'),
      signer: signer,
      client: client,
    );
    final likes = Likes(signer: signer, send: (_, {recipient}) async => true);
    final settings = Settings();
    await tester.pumpWidget(
      LodeMaterialApp(
        home: FeedScreen(
          controller: FeedController(
            api: api,
            languages: const ['en'],
            settings: settings,
            metadataOf: (_) async => null,
          ),
          likes: likes,
          settings: settings,
          identity: Identity(signer),
          authors: NostrClient(),
        ),
      ),
    );

    final started = DateTime.now();
    var position = Duration.zero;
    while (DateTime.now().difference(started) < const Duration(seconds: 30)) {
      await tester.pump(const Duration(milliseconds: 250));
      final videos = find.byType(Video);
      if (videos.evaluate().isEmpty) continue;
      position = tester
          .widget<Video>(videos.first)
          .controller
          .player
          .state
          .position;
      if (position > const Duration(seconds: 2)) break;
    }
    // ignore: avoid_print
    print(
      'PLAYING after ${DateTime.now().difference(started).inMilliseconds} ms, at $position',
    );
    expect(position, greaterThan(const Duration(seconds: 2)));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  });
}
