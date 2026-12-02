import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';

const nip98Kind = 27235;

/// The `Authorization` header of a NIP-98 request to [url].
Future<String> nip98Authorization(
  NostrSigner signer,
  Uri url,
  String method, {
  List<int> body = const [],
}) async {
  final event = await signer.sign(
    Nip01Event(
      pubkey: signer.publicKey,
      kind: nip98Kind,
      tags: [
        ['u', url.toString()],
        ['method', method],
        if (body.isNotEmpty) ['payload', sha256.convert(body).toString()],
      ],
      content: '',
    ),
  );
  return 'Nostr ${base64.encode(utf8.encode(event.toJsonString()))}';
}
