import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lode/feed/disk_image.dart';

void main() {
  late Directory directory;
  late List<Uri> fetched;
  late MockClient client;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('lode');
    fetched = [];
    client = MockClient((request) async {
      fetched.add(request.url);
      if (request.url.path == '/missing.jpg') return http.Response('', 404);
      return http.Response.bytes(Uint8List(100), 200);
    });
  });
  tearDown(() => directory.delete(recursive: true));

  ImageDiskCache cache({int maxBytes = 1 << 20}) => ImageDiskCache(
    Future.value(directory),
    client: client,
    maxBytes: maxBytes,
  );

  Uri image(String name) => Uri.parse('https://cdn.example/$name');

  File keptFile(String name) => File(
    '${directory.path}/${sha256.convert(utf8.encode('${image(name)}'))}',
  );

  test('a profile picture shrinks to cover its circle, never grows', () {
    final photo = coverSize(4000, 3000, 120);
    expect((photo.width, photo.height), (160, 120));
    final icon = coverSize(64, 64, 120);
    expect((icon.width, icon.height), (null, null));
  });

  test('an image fetched once comes from disk on the next launch', () async {
    expect(await cache().load(image('a.jpg')), hasLength(100));
    expect(await cache().load(image('a.jpg')), hasLength(100));
    expect(fetched, [image('a.jpg')]);
  });

  test(
    'a failed fetch keeps nothing, so the next launch tries again',
    () async {
      for (var launch = 0; launch < 2; launch++) {
        await expectLater(
          cache().load(image('missing.jpg')),
          throwsA(isA<HttpException>()),
        );
      }
      expect(fetched, hasLength(2));
    },
  );

  test('pruning drops the least recently used images past the limit', () async {
    final now = DateTime.now();
    for (final (hoursAgo, name) in [(3, 'old'), (2, 'mid'), (1, 'new')]) {
      await cache().load(image(name));
      await keptFile(name)
          .setLastModified(now.subtract(Duration(hours: hoursAgo)));
    }
    await cache(maxBytes: 250).prune();
    expect(keptFile('new').existsSync(), isTrue);
    expect(keptFile('mid').existsSync(), isTrue);
    expect(keptFile('old').existsSync(), isFalse);
  });

  test('without a directory, images come from the network each time', () async {
    final images = ImageDiskCache(Future.value(null), client: client);
    await images.load(image('a.jpg'));
    await images.load(image('a.jpg'));
    expect(fetched, hasLength(2));
  });
}
