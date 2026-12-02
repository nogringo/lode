import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';
import 'package:http/http.dart' as http;

import 'nip98.dart';

class LodeApiException implements Exception {
  LodeApiException(this.statusCode, this.body);

  final int statusCode;
  final String body;

  // The server answers 503 until its first ranking model is built.
  bool get warmingUp => statusCode == 503;

  @override
  String toString() => 'LodeApiException($statusCode, $body)';
}

class Profile {
  const Profile({this.name, this.picture});

  final String? name;
  final String? picture;

  static Profile? tryFromEvent(Object? json) {
    final event = Nip01Event.tryFromJson(json);
    if (event == null) return null;
    try {
      final content = jsonDecode(event.content);
      if (content is! Map) return null;
      String? text(String key) => switch (content[key]) {
        final String value when value.trim().isNotEmpty => value.trim(),
        _ => null,
      };
      return Profile(
        name: text('display_name') ?? text('name'),
        picture: text('picture'),
      );
    } on FormatException {
      return null;
    }
  }
}

class FeedPage {
  const FeedPage({required this.events, required this.profiles});

  final List<Nip01Event> events;
  final Map<String, Profile> profiles;

  factory FeedPage.fromJson(Map<String, dynamic> json) => FeedPage(
    events: [
      for (final raw in json['events'] as List) ?Nip01Event.tryFromJson(raw),
    ],
    profiles: {
      for (final MapEntry(:key, :value)
          in (json['profiles'] as Map<String, dynamic>).entries)
        key: ?Profile.tryFromEvent(value),
    },
  );
}

/// How long a note stayed on screen, from the moment it appeared.
class View {
  const View({required this.id, required this.at, required this.duration});

  final String id;
  final DateTime at;
  final Duration duration;

  Map<String, Object> toJson() => {
    'id': id,
    'at': at.millisecondsSinceEpoch ~/ 1000,
    'ms': duration.inMilliseconds,
  };
}

class LodeApi {
  LodeApi({required this.server, required this.signer, http.Client? client})
    : _client = client ?? http.Client();

  final Uri server;
  final NostrSigner signer;
  final http.Client _client;

  Future<FeedPage> feed({
    required int limit,
    List<String> languages = const [],
    bool sensitive = false,
  }) async {
    final url = _endpoint('/feed', {
      'limit': '$limit',
      if (languages.isNotEmpty) 'lang': languages.join(','),
      if (sensitive) 'sensitive': 'true',
    });
    final response = await _client.get(
      url,
      headers: {'Authorization': await nip98Authorization(signer, url, 'GET')},
    );
    _check(response);
    return FeedPage.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> sendViews(List<View> views) async {
    final url = _endpoint('/views');
    final body = utf8.encode(
      jsonEncode({
        'views': [for (final view in views) view.toJson()],
      }),
    );
    final response = await _client.post(
      url,
      body: body,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': await nip98Authorization(
          signer,
          url,
          'POST',
          body: body,
        ),
      },
    );
    _check(response);
  }

  Uri _endpoint(String path, [Map<String, String>? query]) {
    final base = server.toString().replaceFirst(RegExp(r'/$'), '');
    final url = Uri.parse('$base$path');
    return query == null ? url : url.replace(queryParameters: query);
  }

  void _check(http.Response response) {
    if (response.statusCode >= 300) {
      throw LodeApiException(response.statusCode, response.body);
    }
  }
}
