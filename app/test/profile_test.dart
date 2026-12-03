import 'dart:convert';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/nostr/profile.dart';

Profile profile(String name, {List<List<String>> tags = const []}) =>
    Profile.tryFromEvent(
      Nip01Event(
        pubkey: 'a' * 64,
        kind: 0,
        tags: tags,
        content: jsonEncode({'display_name': name}),
      ),
    )!;

void main() {
  final linux = ['emoji', 'linux', 'https://emoji.example/linux.png'];
  final godot = ['emoji', 'godot', 'https://emoji.example/godot.png'];

  test('a name keeps the custom emoji its tags give', () {
    final named = profile('8Bit | :linux: :godot:', tags: [linux, godot]);
    expect(named.name, '8Bit | :linux: :godot:');
    expect(named.emojis['godot'].toString(), 'https://emoji.example/godot.png');
    expect(named.plainName, '8Bit |');
    expect(displayName('a' * 64, named), '8Bit |');
  });

  test('a shortcode without a tag stays in the plain name', () {
    expect(
      profile('Ana :linux: :wave:', tags: [linux]).plainName,
      'Ana :wave:',
    );
  });

  test('a name made only of custom emoji stays whole', () {
    expect(profile(':linux:', tags: [linux]).plainName, ':linux:');
  });
}
