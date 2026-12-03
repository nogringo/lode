import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

// Relays the Lode server reads, so the ranking learns from what the viewer does.
final _lodeRelays = [
  'wss://relay.primal.net',
  'wss://relay.ditto.pub',
  'wss://relay.nos.social',
  'wss://relay.snort.social',
].map(RelayUrl.parse).toList();

const _inboxBatch = 4;

class NostrClient {
  NostrClient()
    : relays = RelayManager(
        nostrTransportFactory: webSocketTransportFactory(
          compressionEnabled: false,
        ),
      ) {
    _publishes = RelayPublishes(relayManager: relays);
    _nip65 = Nip65Fetcher(
      reqs: RelayReqs(
        relayManager: relays,
        eventVerifier: const Bip340EventVerifier(),
      ),
    );
    // The system cuts sockets in the background, sooner or later.
    _lifecycle = AppLifecycleListener(
      onPause: () => unawaited(relays.suspend()),
      onResume: () => unawaited(relays.resume()),
    );
  }

  final RelayManager relays;
  late final RelayPublishes _publishes;
  late final Nip65Fetcher _nip65;
  late final AppLifecycleListener _lifecycle;

  /// Sends [event] to Lode's relays, and to the read relays of [recipient]
  /// (NIP-65) once they are known. True as soon as one relay accepts it.
  Future<bool> send(Nip01Event event, {String? recipient}) {
    return _anyTrue([
      _publish(event, _lodeRelays),
      if (recipient != null)
        _inboxOf(recipient).then(
          (inbox) => publishInTurn(
            usableInbox(inbox),
            (batch) => _publish(event, batch),
          ),
        ),
    ]);
  }

  Future<bool> _publish(Nip01Event event, Iterable<RelayUrl> urls) async {
    final targets = urls.toList();
    if (targets.isEmpty) return false;
    final publish = _publishes.publish(
      event,
      relays: targets,
      timeout: const Duration(seconds: 10),
    );
    if (kDebugMode) {
      unawaited(
        publish.done.then(
          (outcomes) => debugPrint('nostr: kind ${event.kind} $outcomes'),
        ),
      );
    }
    await for (final outcomes in publish.outcomesStream) {
      if (outcomes.values.any((o) => o.status == RelayPublishStatus.accepted)) {
        return true;
      }
    }
    return false;
  }

  Future<List<RelayUrl>> _inboxOf(String pubkey) async {
    try {
      final relayList = await _nip65.fetch(pubkey);
      return relayList == null ? const [] : readRelaysOf(relayList);
    } catch (error) {
      if (kDebugMode) debugPrint('nostr: no NIP-65 list for $pubkey: $error');
      return const [];
    }
  }

  Future<void> dispose() async {
    _lifecycle.dispose();
    await relays.dispose();
  }
}

/// The relays of [inbox] worth trying, in their order. Lode's relays already
/// get every event, a phone has no Tor, and release builds refuse cleartext.
@visibleForTesting
List<RelayUrl> usableInbox(Iterable<RelayUrl> inbox) => [
  for (final url in inbox)
    if (!_lodeRelays.contains(url) && _isWssOutsideTor(url)) url,
];

bool _isWssOutsideTor(RelayUrl url) {
  final uri = Uri.parse(url);
  return uri.scheme == 'wss' && !uri.host.endsWith('.onion');
}

/// Sends to [urls] [batch] at a time, in order, until one accepts: many relay
/// lists start with paid, private or dead relays.
@visibleForTesting
Future<bool> publishInTurn(
  List<RelayUrl> urls,
  Future<bool> Function(Iterable<RelayUrl> batch) publish, {
  int batch = _inboxBatch,
}) async {
  for (var start = 0; start < urls.length; start += batch) {
    if (await publish(urls.skip(start).take(batch))) return true;
  }
  return false;
}

Future<bool> _anyTrue(List<Future<bool>> attempts) {
  final result = Completer<bool>();
  var left = attempts.length;
  void settle(bool ok) {
    left--;
    if (result.isCompleted) return;
    if (ok) {
      result.complete(true);
    } else if (left == 0) {
      result.complete(false);
    }
  }

  for (final attempt in attempts) {
    attempt.then(settle, onError: (_) => settle(false));
  }
  return result.future;
}
