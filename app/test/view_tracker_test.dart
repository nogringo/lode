import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/view_tracker.dart';
import 'package:lode/storage.dart';

void main() {
  late DateTime now;
  late List<List<View>> sent;
  late bool failing;
  late ViewTracker tracker;

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 10);
    sent = [];
    failing = false;
    tracker = ViewTracker(
      now: () => now,
      batchSize: 3,
      send: (views) async {
        if (failing) throw Exception('offline');
        sent.add(views);
      },
    );
  });

  test('a note counts from when it shows to when the next one does', () {
    tracker.show('a');
    now = now.add(const Duration(seconds: 2));
    tracker.show('b');
    final view = tracker.pending.single;
    expect(view.id, 'a');
    expect(view.at, DateTime.utc(2026, 12, 3, 10));
    expect(view.duration, const Duration(seconds: 2));
  });

  test('a dismissed note ends its view, marked so', () {
    tracker.show('a');
    now = now.add(const Duration(seconds: 4));
    tracker.dismiss('a');
    final view = tracker.pending.single;
    expect(view.id, 'a');
    expect(view.duration, const Duration(seconds: 4));
    expect(view.toJson()['dismissed'], isTrue);
    expect(tracker.showing, isFalse);
  });

  test('time spent outside the app does not count', () {
    tracker.show('a');
    now = now.add(const Duration(seconds: 1));
    tracker.pause();
    now = now.add(const Duration(minutes: 5));
    tracker.resume();
    now = now.add(const Duration(seconds: 3));
    tracker.show(null);
    expect(tracker.pending.map((v) => v.duration.inSeconds), [1, 3]);
  });

  test(
    'views go out once a batch is full, and come back when sending fails',
    () async {
      failing = true;
      for (final id in ['a', 'b', 'c', 'd']) {
        tracker.show(id);
      }
      await tracker.flush();
      expect(sent, isEmpty);
      expect(tracker.pending.map((v) => v.id), ['a', 'b', 'c']);
      failing = false;
      await tracker.flush();
      expect(sent.single.map((v) => v.id), ['a', 'b', 'c']);
      expect(tracker.pending, isEmpty);
    },
  );

  test('a view tells what the viewer did with its note', () {
    tracker.show('a');
    tracker.markShared('a');
    tracker.markProfileOpened('a');
    tracker.addPlayed(
      'a',
      const Duration(seconds: 3),
      const Duration(seconds: 4),
    );
    tracker.addPlayed(
      'a',
      const Duration(seconds: 2),
      const Duration(seconds: 4),
    );
    tracker.markShared('b');
    tracker.show('b');
    tracker.show(null);

    final [a, b] = tracker.pending;
    expect(a.toJson(), containsPair('shared', true));
    expect(a.toJson(), containsPair('opened_profile', true));
    expect(a.toJson(), containsPair('played_ms', 5000));
    expect(a.toJson(), containsPair('video_ms', 4000));
    expect(b.toJson().keys, ['id', 'at', 'ms']);
  });

  group('kept on disk', () {
    late JsonFile file;

    setUp(() async {
      final directory = await Directory.systemTemp.createTemp('lode');
      addTearDown(() => directory.delete(recursive: true));
      file = JsonFile(File('${directory.path}/views.json'));
    });

    Future<ViewTracker> launch(
      String pubkey, {
      Future<void> Function()? sending,
    }) async {
      final tracker = ViewTracker(
        now: () => now,
        file: file,
        pubkey: pubkey,
        send: (views) async {
          await sending?.call();
          if (failing) throw Exception('offline');
          sent.add(views);
        },
      );
      await tracker.load();
      return tracker;
    }

    test('views the server did not take go out on the next launch', () async {
      failing = true;
      final first = await launch('alice');
      first.show('a');
      first.markShared('a');
      first.show(null);
      await first.flush();
      await pumpEventQueue();

      failing = false;
      await launch('alice');
      await pumpEventQueue();
      final view = sent.single.single;
      expect(view.id, 'a');
      expect(view.shared, isTrue);
    });

    test('views kept under another key stay unsent', () async {
      failing = true;
      final first = await launch('alice');
      first.show('a');
      first.show(null);
      await first.flush();
      await pumpEventQueue();

      failing = false;
      await launch('bob');
      await pumpEventQueue();
      expect(sent, isEmpty);
    });

    test('a view on its way stays on disk until the server takes it', () async {
      final answer = Completer<void>();
      final tracker = await launch('alice', sending: () => answer.future);
      tracker.show('a');
      tracker.show(null);
      final sending = tracker.flush();
      await pumpEventQueue();
      expect((await file.read() as Map)['views'], hasLength(1));

      answer.complete();
      await sending;
      await pumpEventQueue();
      expect((await file.read() as Map)['views'], isEmpty);
    });
  });
}
