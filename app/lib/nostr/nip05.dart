import 'dart:convert';

import 'package:http/http.dart' as http;

/// Whether the NIP-05 [address] names [pubkey], as its domain's
/// `/.well-known/nostr.json` says.
Future<bool> nip05Names(
  String address,
  String pubkey,
  http.Client client,
) async {
  final at = address.lastIndexOf('@');
  final name = (at < 0 ? '_' : address.substring(0, at)).toLowerCase();
  final domain = address.substring(at + 1).toLowerCase();
  if (name.isEmpty || domain.isEmpty) return false;
  try {
    final url = Uri.https(domain, '/.well-known/nostr.json', {'name': name});
    // NIP-05: fetchers must ignore redirects.
    final request = http.Request('GET', url)..followRedirects = false;
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return false;
    final json = jsonDecode(response.body);
    return json is Map && json['names'] is Map && json['names'][name] == pubkey;
  } catch (_) {
    return false;
  }
}

/// How [address] shows: its bare domain when it names the domain itself.
String nip05Label(String address) =>
    address.startsWith('_@') ? address.substring(2) : address;
