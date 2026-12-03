import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lode/settings.dart';
import 'package:lode/storage.dart';

void main() {
  late Directory directory;

  setUp(() async => directory = await Directory.systemTemp.createTemp('lode'));
  tearDown(() => directory.delete(recursive: true));

  JsonFile file(String name) => JsonFile(File('${directory.path}/$name'));

  test('a missing or broken file reads as nothing', () async {
    expect(await file('missing.json').read(), isNull);
    await File('${directory.path}/broken.json').writeAsString('{"a":');
    expect(await file('broken.json').read(), isNull);
  });

  test(
    'a read sees every write asked for before it, the last one winning',
    () async {
      final json = file('doc.json');
      json.write({'n': 1}).ignore();
      json.write({'n': 2}).ignore();
      expect(await json.read(), {'n': 2});
      expect(await file('doc.json').read(), {'n': 2});
    },
  );

  test('settings come back on the next launch', () async {
    final settings = await Settings.load(file('settings.json'));
    expect(settings.sensitive, isFalse);
    settings
      ..sensitive = true
      ..backedUp = true
      ..muted = true;
    final reloaded = await Settings.load(settings.file!);
    expect(reloaded.sensitive, isTrue);
    expect(reloaded.backedUp, isTrue);
    expect(reloaded.muted, isTrue);
    expect(reloaded.backupOffered, isFalse);
  });
}
