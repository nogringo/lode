import 'dart:convert';

import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/feed_controller.dart';
import 'package:lode/settings.dart';

import 'support.dart';

void main() {
  test('people the server has no profile of are named from relays', () async {
    final bob = 'b' * 64;
    final carol = 'c' * 64;
    final names = {alice: 'Alice', carol: 'Carol'};
    final asked = <String>[];
    final controller = FeedController(
      api: LodeApi(
        server: Uri.parse('http://lode.test'),
        signer: newSigner(),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'events': [
                noteBy(
                  alice,
                  'cc nostr:${Npub(bob).encode()} nostr:${Npub(carol).encode()}',
                ).toJson(),
              ],
              'profiles': {
                bob: profileOf(bob, {'name': 'Bob'}).toJson(),
              },
            }),
            200,
          ),
        ),
      ),
      languages: const [],
      settings: Settings(),
      moderation: viewerForTests().moderation,
      metadataOf: (pubkey) async {
        asked.add(pubkey);
        return profileOf(pubkey, {'name': names[pubkey]!});
      },
    );
    await controller.loadMore();
    await pumpEventQueue();
    expect(asked, unorderedEquals([alice, carol]));
    expect(controller.items.single.profile?.name, 'Alice');
    expect(controller.items.single.content.plainText, 'cc @Bob @Carol');
  });
}
