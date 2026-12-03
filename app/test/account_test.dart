import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/account/backup_screen.dart';
import 'package:lode/account/keys.dart';
import 'package:lode/account/restore_screen.dart';
import 'package:lode/identity.dart';
import 'package:lode/settings.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  late Identity identity;
  late Settings settings;
  late String? copied;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    identity = Identity(newSigner());
    settings = Settings();
    copied = null;
  });

  void catchClipboard(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
  }

  /// Opens [screen] over a first page, as the settings do over the feed.
  Future<void> open(WidgetTester tester, Widget screen) async {
    await pumpLode(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => screen)),
          child: const Text('first page'),
        ),
      ),
    );
    await tester.tap(find.text('first page'));
    await tester.pumpAndSettle();
  }

  // scrypt runs in an isolate, outside the test's fake clock.
  Future<void> letScryptRun(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a key locked with a password can be copied out', (tester) async {
    catchClipboard(tester);
    await open(
      tester,
      BackupScreen(identity: identity, settings: settings, logN: 1),
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'correct horse');
    await tester.enterText(fields.at(1), 'correct hors');
    await tester.pump();
    expect(find.text('The passwords differ.'), findsOneWidget);
    await tester.enterText(fields.at(1), 'correct horse');
    await tester.pump();

    await tester.tap(find.text('Lock my key'));
    await letScryptRun(tester);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    expect(copied, startsWith('ncryptsec1'));
    expect(settings.backedUp, isTrue);
    final opened = await tester.runAsync(
      () => openPastedKey(PastedKey.tryParse(copied!)!, 'correct horse'),
    );
    expect(opened, identity.privateKey);
  });

  testWidgets('the bare nsec shows only when asked for', (tester) async {
    catchClipboard(tester);
    await open(tester, BackupScreen(identity: identity, settings: settings));
    final nsec = Nsec(identity.privateKey).encode();
    expect(find.text(nsec), findsNothing);

    await tester.ensureVisible(find.text('Show the key'));
    await tester.tap(find.text('Show the key'));
    await tester.pumpAndSettle();
    expect(find.text(nsec), findsOneWidget);
  });

  testWidgets('restoring an nsec replaces the key and goes back', (
    tester,
  ) async {
    final restored = newSigner();
    await open(tester, RestoreScreen(identity: identity, settings: settings));
    await tester.enterText(
      find.byType(TextField),
      Nsec(restored.privateKey!).encode(),
    );
    await tester.pump();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(
      find.text('The current key is not backed up: its account will be lost.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();

    expect(identity.signer.publicKey, restored.publicKey);
    expect(settings.backedUp, isTrue);
    expect(find.text('first page'), findsOneWidget);
  });

  testWidgets('a locked key asks for its password, and says when it is wrong', (
    tester,
  ) async {
    final restored = newSigner();
    final locked = (await tester.runAsync(
      () => lockKey(restored.privateKey!, 'secret', logN: 1),
    ))!;
    final before = identity.signer.publicKey;
    await open(tester, RestoreScreen(identity: identity, settings: settings));
    await tester.enterText(find.byType(TextField), 'not a key');
    await tester.pump();
    expect(
      find.text('This is neither an nsec nor an ncryptsec.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), locked);
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'guess');
    await tester.pump();
    await tester.tap(find.text('Restore'));
    await letScryptRun(tester);
    expect(find.text('Wrong password.'), findsOneWidget);
    expect(identity.signer.publicKey, before);

    await tester.enterText(find.byType(TextField).last, 'secret');
    await tester.pump();
    await tester.tap(find.text('Restore'));
    await letScryptRun(tester);
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(identity.signer.publicKey, restored.publicKey);
  });
}
