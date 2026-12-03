import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';
import 'package:http/http.dart' as http;

import '../nostr/profile.dart';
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
        key: ?Profile.tryFromJson(value),
    },
  );
}

/// How long a note stayed on screen, from the moment it appeared, and what
/// the viewer did with it meanwhile.
class View {
  const View({
    required this.id,
    required this.at,
    required this.duration,
    this.dismissed = false,
    this.shared = false,
    this.openedProfile = false,
    this.played,
    this.videoLength,
  });

  final String id;
  final DateTime at;
  final Duration duration;

  /// Whether the viewer said they are not interested in the note.
  final bool dismissed;

  final bool shared;

  /// Whether the viewer opened the note's author.
  final bool openedProfile;

  /// How long the note's video played, replays included, out of
  /// [videoLength].
  final Duration? played;
  final Duration? videoLength;

  static View? tryFromJson(Object? json) {
    if (json is! Map) return null;
    if (json case {
      'id': final String id,
      'at': final int at,
      'ms': final int ms,
    }) {
      return View(
        id: id,
        at: DateTime.fromMillisecondsSinceEpoch(at * 1000, isUtc: true),
        duration: Duration(milliseconds: ms),
        dismissed: json['dismissed'] == true,
        shared: json['shared'] == true,
        openedProfile: json['opened_profile'] == true,
        played: _duration(json['played_ms']),
        videoLength: _duration(json['video_ms']),
      );
    }
    return null;
  }

  Map<String, Object> toJson() => {
    'id': id,
    'at': at.millisecondsSinceEpoch ~/ 1000,
    'ms': duration.inMilliseconds,
    if (dismissed) 'dismissed': true,
    if (shared) 'shared': true,
    if (openedProfile) 'opened_profile': true,
    if (played case final played?) 'played_ms': played.inMilliseconds,
    if (videoLength case final length?) 'video_ms': length.inMilliseconds,
  };
}

Duration? _duration(Object? milliseconds) =>
    milliseconds is int ? Duration(milliseconds: milliseconds) : null;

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
