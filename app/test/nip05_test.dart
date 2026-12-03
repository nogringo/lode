import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lode/nostr/nip05.dart';

void main() {
  final pubkey = 'a' * 64;
  late List<Uri> asked;
  final client = MockClient((request) async {
    asked.add(request.url);
    return switch (request.url.host) {
      'good.example' => http.Response(
        jsonEncode({
          'names': {'bob': pubkey, '_': pubkey},
        }),
        200,
      ),
      _ => http.Response('', 404),
    };
  });

  setUp(() => asked = []);

  test('an address is verified by its domain', () async {
    expect(await nip05Names('Bob@good.example', pubkey, client), isTrue);
    expect(
      asked.single,
      Uri.parse('https://good.example/.well-known/nostr.json?name=bob'),
    );
    expect(await nip05Names('good.example', pubkey, client), isTrue);
  });

  test(
    'another key, or a domain that does not answer, verifies nothing',
    () async {
      expect(await nip05Names('bob@good.example', 'c' * 64, client), isFalse);
      expect(await nip05Names('bob@bad.example', pubkey, client), isFalse);
      expect(await nip05Names('@good.example', pubkey, client), isFalse);
    },
  );

  test('an address of the domain itself shows as the domain', () {
    expect(nip05Label('_@good.example'), 'good.example');
    expect(nip05Label('bob@good.example'), 'bob@good.example');
  });
}
