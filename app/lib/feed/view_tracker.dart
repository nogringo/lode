import '../api/lode_api.dart';
import '../storage.dart';

/// Times how long each note stays on screen, notes what the viewer does with
/// it, and sends the views in batches.
///
/// Until the server takes them, views are kept in [file] under [pubkey], the
/// key they are sent under, so the next launch sends those the system cut
/// short. The server keeps one view per note and start time, so a view sent
/// twice counts once.
class ViewTracker {
  ViewTracker({
    required this.send,
    this.file,
    this.pubkey = '',
    DateTime Function()? now,
    this.batchSize = 10,
    this.maxPending = 500,
  }) : _now = now ?? DateTime.now;

  final Future<void> Function(List<View> views) send;
  final JsonFile? file;
  final String pubkey;
  final DateTime Function() _now;
  final int batchSize;

  /// Beyond it, the oldest views are dropped while the server is unreachable.
  final int maxPending;

  final _pending = <View>[];
  List<View> _sending = const [];
  Future<void>? _loading;
  String? _current;
  DateTime? _since;

  // What the viewer did with the note on screen, since its view started.
  bool _shared = false;
  bool _openedProfile = false;
  Duration? _played;
  Duration? _videoLength;

  List<View> get pending => List.unmodifiable(_pending);

  bool get showing => _current != null;

  /// The note on screen, or null.
  String? get current => _current;

  /// Brings back the views an earlier launch kept for [pubkey], and sends
  /// them.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final json = await file?.read();
    if (json
        case {'pubkey': final String owner, 'views': final List<dynamic> saved}
        when owner == pubkey) {
      _pending.insertAll(0, [for (final raw in saved) ?View.tryFromJson(raw)]);
      _trim();
    }
    if (_pending.isNotEmpty) flush();
  }

  /// The note now on screen, or null when none is.
  void show(String? id) {
    _close();
    _forgetActions();
    _current = id;
    _since = id == null ? null : _now();
    if (_pending.length >= batchSize) flush();
  }

  /// The viewer is not interested in [id]: its view ends now, marked so.
  void dismiss(String id) {
    final now = _now();
    final since = id == _current ? _since : null;
    _add(
      _view(
        id,
        at: since ?? now,
        duration: since == null ? Duration.zero : now.difference(since),
        dismissed: true,
        actions: id == _current,
      ),
    );
    if (id == _current) {
      _current = null;
      _since = null;
      _forgetActions();
    }
    if (_pending.length >= batchSize) flush();
  }

  /// The viewer shared [id], if it is the note on screen.
  void markShared(String id) {
    if (id == _current) _shared = true;
  }

  /// The viewer opened the author of [id], if it is the note on screen.
  void markProfileOpened(String id) {
    if (id == _current) _openedProfile = true;
  }

  /// The video of [id], if it is the note on screen, played [step] more.
  void addPlayed(String id, Duration step, Duration length) {
    if (id != _current) return;
    _played = (_played ?? Duration.zero) + step;
    _videoLength = length;
  }

  /// The app left the screen: the note stops counting until [resume].
  void pause() => _close();

  void resume() {
    if (_current != null && _since == null) _since = _now();
  }

  Future<void> flush() async {
    if (_sending.isNotEmpty || _pending.isEmpty) return;
    final batch = _sending = List.of(_pending);
    _pending.clear();
    try {
      await send(batch);
    } catch (_) {
      _pending.insertAll(0, batch);
      _trim();
    } finally {
      _sending = const [];
      _save();
    }
  }

  void _close() {
    final id = _current;
    final since = _since;
    if (id == null || since == null) return;
    _add(_view(id, at: since, duration: _now().difference(since)));
    _since = null;
    _forgetActions();
  }

  View _view(
    String id, {
    required DateTime at,
    required Duration duration,
    bool dismissed = false,
    bool actions = true,
  }) => View(
    id: id,
    at: at,
    duration: duration,
    dismissed: dismissed,
    shared: actions && _shared,
    openedProfile: actions && _openedProfile,
    played: actions ? _played : null,
    videoLength: actions ? _videoLength : null,
  );

  void _forgetActions() {
    _shared = false;
    _openedProfile = false;
    _played = null;
    _videoLength = null;
  }

  void _add(View view) {
    _pending.add(view);
    _save();
  }

  void _trim() {
    if (_pending.length > maxPending) {
      _pending.removeRange(0, _pending.length - maxPending);
    }
  }

  // Waits for the views kept earlier, which it would otherwise overwrite.
  void _save() {
    final file = this.file;
    if (file == null) return;
    (_loading ?? Future<void>.value()).then((_) {
      final unsent = [..._sending, ..._pending];
      return file.write({
        'pubkey': pubkey,
        'views': [for (final view in unsent) view.toJson()],
      });
    }).ignore();
  }
}
