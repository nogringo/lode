import 'dart:async';
import 'dart:math';

import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';

import '../controller.dart';
import '../nostr/send.dart';

const followListKind = 3;
const muteListKind = 10000;

/// Reads the newest [kind] list of [pubkey] from relays.
typedef LookUpList = Future<EventLookup> Function(int kind, String pubkey);

/// People the viewer lists on Nostr, such as their follows (NIP-02) or the
/// authors they block (NIP-51 mute list): the public `p` tags of their newest
/// list.
///
/// A change goes out as a new version of that list, its other tags and its
/// content kept. Nothing goes out until the relays have said what the list
/// holds, or that there is none: a list made from nothing would replace the
/// viewer's real one.
class PeopleList extends Controller {
  PeopleList({
    required this.kind,
    required this.signer,
    required this.lookUp,
    required this.send,
  });

  final int kind;
  final NostrSigner signer;
  final LookUpList lookUp;
  final SendEvent send;

  Nip01Event? _list;
  Future<bool>? _loading;
  Future<void> _changes = Future.value();
  int _changeCount = 0;

  // Changes on their way, shown at once, by pubkey.
  final _pending = <String, ({bool listed, int change})>{};

  bool contains(String pubkey) =>
      _pending[pubkey]?.listed ?? _names(_list, pubkey);

  /// Everyone listed, changes on their way included.
  Set<String> get people => {
    for (final tag in _list?.tags ?? const <List<String>>[])
      if (_pubkeyOf(tag) case final pubkey? when contains(pubkey)) pubkey,
    for (final MapEntry(key: pubkey, value: (:listed, change: _))
        in _pending.entries)
      if (listed) pubkey,
  };

  /// False while no relay has answered. A later call asks them again.
  Future<bool> load() => _loading ??= _lookUp();

  Future<bool> _lookUp() async {
    final EventLookup lookup;
    try {
      lookup = await lookUp(kind, signer.publicKey);
    } catch (_) {
      _loading = null;
      return false;
    }
    if (lookup is EventUnavailable) {
      _loading = null;
      return false;
    }
    if (lookup case EventFound(:final event)) _list = event;
    update();
    return true;
  }

  /// False when the list could not be read or reach any relay: the change is
  /// then taken back. So are the other methods that change it.
  Future<bool> add(String pubkey) => _change(pubkey, true);

  Future<bool> remove(String pubkey) => _change(pubkey, false);

  Future<bool> toggle(String pubkey) => _change(pubkey, !contains(pubkey));

  Future<bool> _change(String pubkey, bool listed) {
    final change = ++_changeCount;
    _pending[pubkey] = (listed: listed, change: change);
    update();
    final published = _changes.then((_) => _publish(pubkey, listed));
    _changes = published;
    return published.whenComplete(() {
      if (_pending[pubkey]?.change == change) _pending.remove(pubkey);
      update();
    });
  }

  Future<bool> _publish(String pubkey, bool listed) async {
    try {
      if (!await load()) return false;
      final previous = _list;
      if (_names(previous, pubkey) == listed) return true;
      final list = await signer.sign(
        Nip01Event(
          pubkey: signer.publicKey,
          kind: kind,
          tags: [
            for (final tag in previous?.tags ?? const <List<String>>[])
              if (_pubkeyOf(tag) != pubkey) tag,
            if (listed) ['p', pubkey],
          ],
          content: previous?.content ?? '',
          // Of two versions from the same second, the lowest id wins (NIP-01).
          createdAt: max(_now(), (previous?.createdAt ?? 0) + 1),
        ),
      );
      if (!await send(list)) return false;
      _list = list;
      return true;
    } catch (_) {
      return false;
    }
  }
}

String? _pubkeyOf(List<String> tag) =>
    tag.length > 1 && tag[0] == 'p' ? tag[1] : null;

bool _names(Nip01Event? list, String pubkey) =>
    list?.tags.any((tag) => _pubkeyOf(tag) == pubkey) ?? false;

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
