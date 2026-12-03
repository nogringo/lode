import '../api/lode_api.dart';

/// Times how long each note stays on screen and sends the views in batches.
class ViewTracker {
  ViewTracker({
    required this.send,
    DateTime Function()? now,
    this.batchSize = 10,
    this.maxPending = 500,
  }) : _now = now ?? DateTime.now;

  final Future<void> Function(List<View> views) send;
  final DateTime Function() _now;
  final int batchSize;

  /// Beyond it, the oldest views are dropped while the server is unreachable.
  final int maxPending;

  final _pending = <View>[];
  String? _current;
  DateTime? _since;
  bool _sending = false;

  List<View> get pending => List.unmodifiable(_pending);

  bool get showing => _current != null;

  /// The note on screen, or null.
  String? get current => _current;

  /// The note now on screen, or null when none is.
  void show(String? id) {
    _close();
    _current = id;
    _since = id == null ? null : _now();
    if (_pending.length >= batchSize) flush();
  }

  /// The viewer is not interested in [id]: its view ends now, marked so.
  void dismiss(String id) {
    final now = _now();
    final since = id == _current ? _since : null;
    _pending.add(
      View(
        id: id,
        at: since ?? now,
        duration: since == null ? Duration.zero : now.difference(since),
        dismissed: true,
      ),
    );
    if (id == _current) {
      _current = null;
      _since = null;
    }
    if (_pending.length >= batchSize) flush();
  }

  /// The app left the screen: the note stops counting until [resume].
  void pause() => _close();

  void resume() {
    if (_current != null && _since == null) _since = _now();
  }

  Future<void> flush() async {
    if (_sending || _pending.isEmpty) return;
    _sending = true;
    final batch = List.of(_pending);
    _pending.clear();
    try {
      await send(batch);
    } catch (_) {
      _pending.insertAll(0, batch);
      if (_pending.length > maxPending) {
        _pending.removeRange(0, _pending.length - maxPending);
      }
    } finally {
      _sending = false;
    }
  }

  void _close() {
    final id = _current;
    final since = _since;
    if (id == null || since == null) return;
    _pending.add(View(id: id, at: since, duration: _now().difference(since)));
    _since = null;
  }
}
