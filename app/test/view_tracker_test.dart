import 'package:flutter_test/flutter_test.dart';
import 'package:lode/api/lode_api.dart';
import 'package:lode/feed/view_tracker.dart';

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
}
