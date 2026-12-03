import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_nip49/dostr_nip49.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/account/keys.dart';

void main() {
  final privateKey = Bip340.generateKeyPair().privateKey;

  test('a pasted nsec opens without a password', () async {
    final pasted = PastedKey.tryParse('  ${Nsec(privateKey).encode()}\n');
    expect(pasted, isA<PlainKey>());
    expect(await openPastedKey(pasted!, ''), privateKey);
  });

  test('a locked key opens with its password only', () async {
    final locked = await lockKey(privateKey, 'correct horse', logN: 1);
    expect(locked, startsWith('ncryptsec1'));
    final pasted = PastedKey.tryParse(locked);
    expect(pasted, isA<EncryptedKey>());
    expect(await openPastedKey(pasted!, 'correct horse'), privateKey);
    await expectLater(
      openPastedKey(pasted, 'wrong'),
      throwsA(isA<Nip49WrongPasswordException>()),
    );
  });

  test('anything else is not a key', () {
    expect(PastedKey.tryParse(''), isNull);
    expect(PastedKey.tryParse(privateKey), isNull);
    expect(PastedKey.tryParse(Npub('a' * 64).encode()), isNull);
  });
}
