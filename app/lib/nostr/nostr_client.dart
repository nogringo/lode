import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_fetchers/dostr_fetchers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../profile/author_controller.dart';
import 'nip05.dart';
import 'notes.dart';

// Relays the Lode server reads, so the ranking learns from what the viewer does.
final _lodeRelays = [
  'wss://relay.primal.net',
  'wss://relay.ditto.pub',
  'wss://relay.nos.social',
  'wss://relay.snort.social',
].map(RelayUrl.parse).toList();

/// Relays to name in a link to a note: the Lode server reads them, so most of
/// what it serves is there.
List<String> get relayHints => _lodeRelays.take(2).toList();

const _relayBatch = 4;

class NostrClient implements AuthorSource {
  NostrClient({http.Client? client})
    : relays = RelayManager(
        nostrTransportFactory: webSocketTransportFactory(
          compressionEnabled: false,
        ),
      ),
      _client = client ?? http.Client() {
    _publishes = RelayPublishes(relayManager: relays);
    _reqs = RelayReqs(
      relayManager: relays,
      eventVerifier: const Bip340EventVerifier(),
    );
    _nip65 = Nip65Fetcher(reqs: _reqs);
    _metadata = MetadataFetcher(reqs: _reqs, nip65Fetcher: _nip65);
    // The system cuts sockets in the background, sooner or later.
    _lifecycle = AppLifecycleListener(
      onPause: () => unawaited(relays.suspend()),
      onResume: () => unawaited(relays.resume()),
    );
  }

  final RelayManager relays;
  final http.Client _client;
  late final RelayPublishes _publishes;
  late final RelayReqs _reqs;
  late final Nip65Fetcher _nip65;
  late final MetadataFetcher _metadata;
  late final AppLifecycleListener _lifecycle;
  final _lists = <int, OutboxFetcher>{};

  /// Sends [event] to Lode's relays, and to the write relays of its author
  /// and the read relays of [recipient] (NIP-65) once they are known. True as
  /// soon as one relay accepts it.
  Future<bool> send(Nip01Event event, {String? recipient}) {
    return _anyTrue([
      _publish(event, _lodeRelays),
      _relaysOf(
        event.pubkey,
        writeRelaysOf,
      ).then((outbox) => _publish(event, usableRelays(outbox))),
      if (recipient != null)
        _inboxOf(recipient).then(
          (inbox) => publishInTurn(
            usableRelays(inbox),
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

  Future<List<RelayUrl>> _inboxOf(String pubkey) =>
      _relaysOf(pubkey, readRelaysOf);

  Future<List<RelayUrl>> _relaysOf(
    String pubkey,
    List<RelayUrl> Function(Nip01Event relayList) pick,
  ) async {
    try {
      final relayList = await _nip65.fetch(pubkey);
      return relayList == null ? const [] : pick(relayList);
    } catch (error) {
      if (kDebugMode) debugPrint('nostr: no NIP-65 list for $pubkey: $error');
      return const [];
    }
  }

  /// The newest [kind] list of [pubkey], from their write relays (NIP-65),
  /// indexers and Lode's relays, asked again on each call.
  Future<EventLookup> listOf(int kind, String pubkey) => _lists
      .putIfAbsent(
        kind,
        () => OutboxFetcher(
          reqs: _reqs,
          kind: kind,
          nip65Fetcher: _nip65,
          relays: {...defaultIndexerRelays, ..._lodeRelays}.toList(),
          maxAge: Duration.zero,
        ),
      )
      .lookup(pubkey);

  @override
  Future<Nip01Event?> metadataOf(String pubkey) async {
    try {
      return await _metadata.fetch(pubkey);
    } catch (error) {
      if (kDebugMode) debugPrint('nostr: no profile for $pubkey: $error');
      return null;
    }
  }

  /// The latest content of [pubkey], from a few of their write relays
  /// (NIP-65) and Lode's.
  @override
  Future<List<Nip01Event>> notesOf(String pubkey, {int limit = 50}) async {
    final outbox = usableRelays(await _relaysOf(pubkey, writeRelaysOf));
    final filter = Filter(authors: [pubkey], kinds: contentKinds, limit: limit);
    final notes = <String, Nip01Event>{};
    try {
      final req = _reqs.req(
        relays: {
          for (final url in [...outbox.take(_relayBatch), ..._lodeRelays])
            url: [filter],
        },
        name: 'notes of $pubkey',
        timeout: const Duration(seconds: 6),
      );
      await for (final RelayReqEvent(:event) in req.events) {
        if (event.pubkey == pubkey) notes[event.id] = event;
      }
    } catch (error) {
      if (kDebugMode) debugPrint('nostr: notes of $pubkey: $error');
    }
    return notes.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<bool> verifyNip05(String address, String pubkey) =>
      nip05Names(address, pubkey, _client);

  Future<void> dispose() async {
    _lifecycle.dispose();
    await relays.dispose();
  }
}

/// The relays of a NIP-65 list worth trying, in their order. Lode's relays are
/// always asked, a phone has no Tor, and release builds refuse cleartext.
@visibleForTesting
List<RelayUrl> usableRelays(Iterable<RelayUrl> relayList) => [
  for (final url in relayList)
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
  int batch = _relayBatch,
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
