import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';

/// What an author's kind 0 says about them.
class Profile {
  const Profile({
    this.name,
    this.picture,
    this.banner,
    this.about,
    this.nip05,
    this.website,
  });

  final String? name;
  final String? picture;
  final String? banner;
  final String? about;
  final String? nip05;
  final String? website;

  static Profile? tryFromJson(Object? json) =>
      switch (Nip01Event.tryFromJson(json)) {
        final event? => tryFromEvent(event),
        null => null,
      };

  static Profile? tryFromEvent(Nip01Event event) {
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
        banner: text('banner'),
        about: text('about'),
        nip05: text('nip05'),
        website: text('website'),
      );
    } on FormatException {
      return null;
    }
  }
}

/// The name [profile] gives [pubkey], or the start of its npub.
String displayName(String pubkey, Profile? profile) =>
    profile?.name ?? '${Npub(pubkey).encode().substring(0, 12)}...';

/// The profiles [metadataOf] finds for [pubkeys], asked all at once.
Future<Map<String, Profile>> profilesOf(
  Iterable<String> pubkeys,
  Future<Nip01Event?> Function(String pubkey) metadataOf,
) async {
  final profiles = <String, Profile>{};
  await [
    for (final pubkey in pubkeys)
      metadataOf(pubkey).then((event) {
        if (event == null) return;
        if (Profile.tryFromEvent(event) case final profile?) {
          profiles[pubkey] = profile;
        }
      }),
  ].wait;
  return profiles;
}
