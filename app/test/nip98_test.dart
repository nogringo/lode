import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/api/nip98.dart';

Nip01Event decode(String header) {
  expect(header, startsWith('Nostr '));
  return Nip01Event.fromJson(
    jsonDecode(utf8.decode(base64.decode(header.substring(6)))),
  );
}

void main() {
  final signer = Bip340Signer(Bip340.generateKeyPair().privateKey);
  final url = Uri.parse('http://localhost:8000/feed?limit=10&lang=fr%2Cen-US');

  test('a GET signs the exact url and the method, with no payload', () async {
    final event = decode(await nip98Authorization(signer, url, 'GET'));
    expect(event.kind, 27235);
    expect(event.pubkey, signer.publicKey);
    expect(event.tags, [
      ['u', 'http://localhost:8000/feed?limit=10&lang=fr%2Cen-US'],
      ['method', 'GET'],
    ]);
    expect(await const Bip340EventVerifier().verify(event), isTrue);
  });

  test('a body is bound by its sha256', () async {
    final body = utf8.encode('{"views":[]}');
    final event = decode(
      await nip98Authorization(signer, url, 'POST', body: body),
    );
    expect(event.tags.last, ['payload', sha256.convert(body).toString()]);
  });
}
