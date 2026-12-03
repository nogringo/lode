import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/account/unreadable_key_screen.dart';
import 'package:lode/identity.dart';

import 'support.dart';

/// Holds a key it cannot decrypt, as after a Keystore failure.
class UnreadableStorage extends Fake implements FlutterSecureStorage {
  final written = <String?>[];

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => Future.error(
    PlatformException(code: 'Exception encountered', message: 'unwrap'),
  );

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => written.add(value);
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('a key the phone cannot read is never replaced on its own', () async {
    final storage = UnreadableStorage();
    await expectLater(
      Identity.load(storage),
      throwsA(isA<PlatformException>()),
    );
    expect(storage.written, isEmpty);
  });

  test('the first launch makes a key that the next ones read', () async {
    final made = await Identity.load();
    final read = await Identity.load();
    expect(read.signer.publicKey, made.signer.publicKey);
  });

  test('starting over puts a new key in place of the old one', () async {
    final old = await Identity.load();
    final fresh = await Identity.startOver();
    expect(fresh.signer.publicKey, isNot(old.signer.publicKey));
    expect((await Identity.load()).signer.publicKey, fresh.signer.publicKey);
  });

  testWidgets('a key that cannot be read waits for the viewer to start over', (
    tester,
  ) async {
    var retries = 0;
    var startedOver = false;
    await pumpLode(
      tester,
      UnreadableKeyScreen(
        retry: () async {
          retries++;
          return false;
        },
        startOver: () async => startedOver = true,
      ),
    );

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(retries, 1);
    expect(find.text("It didn't work. Try again in a moment."), findsOne);

    await tester.tap(find.text('Start over with a new key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(startedOver, isFalse);

    await tester.tap(find.text('Start over with a new key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start over'));
    await tester.pumpAndSettle();
    expect(startedOver, isTrue);
  });
}
