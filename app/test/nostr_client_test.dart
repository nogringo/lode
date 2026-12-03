import 'package:dostr_core/dostr_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/nostr/nostr_client.dart';

List<RelayUrl> urls(List<String> raw) => raw.map(RelayUrl.parse).toList();

void main() {
  test('relay lists skip Lode relays, Tor and cleartext relays, in order', () {
    final inbox = urls([
      'wss://a.example',
      'wss://relay.primal.net',
      'ws://2pbkpndvpeebljfvjew6auq63lndzszqnntct5aqfmazslerzxe75kad.onion',
      'ws://b.example',
      'wss://c.onion',
      'wss://d.example',
    ]);

    expect(usableRelays(inbox), urls(['wss://a.example', 'wss://d.example']));
  });

  group('publishInTurn', () {
    final six = urls([for (var i = 1; i <= 6; i++) 'wss://r$i.example']);

    test('stops at the first batch a relay accepts', () async {
      final sent = <List<RelayUrl>>[];
      final accepted = await publishInTurn(six, (batch) async {
        sent.add(batch.toList());
        return true;
      }, batch: 4);

      expect(accepted, isTrue);
      expect(sent, [six.take(4).toList()]);
    });

    test('moves on to the next relays while none accepts', () async {
      final sent = <List<RelayUrl>>[];
      final accepted = await publishInTurn(six, (batch) async {
        sent.add(batch.toList());
        return sent.length == 2;
      }, batch: 4);

      expect(accepted, isTrue);
      expect(sent, [six.take(4).toList(), six.skip(4).toList()]);
    });

    test('is false once the list runs out', () async {
      var batches = 0;
      final accepted = await publishInTurn(six, (_) async {
        batches++;
        return false;
      }, batch: 4);

      expect(accepted, isFalse);
      expect(batches, 2);
    });

    test('sends nothing for an empty list', () async {
      var batches = 0;
      final accepted = await publishInTurn([], (_) async {
        batches++;
        return true;
      });

      expect(accepted, isFalse);
      expect(batches, 0);
    });
  });
}
