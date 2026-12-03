import 'package:dostr_fetchers/dostr_fetchers.dart';
import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/account/blocked_screen.dart';
import 'package:lode/account/people_list.dart';
import 'package:lode/nostr/profile.dart';
import 'package:lode/profile/profile_screen.dart';

import 'support.dart';

void main() {
  testWidgets('a profile shows who the author is, then their notes', (
    tester,
  ) async {
    await pumpLode(
      tester,
      ProfileScreen(
        pubkey: alice,
        profile: const Profile(name: 'Alice'),
        viewer: viewerForTests(),
        source: FakeAuthors(
          metadata: profileOf(alice, {
            'name': 'Alice Liddell',
            'about': 'Curious about rabbit holes.',
            'nip05': 'alice@wonder.example',
            'website': 'wonder.example',
          }),
          notes: [
            noteBy(alice, 'Down the rabbit hole'),
            noteBy(
              alice,
              'A reply',
              tags: [
                ['e', 'b' * 64, '', 'reply'],
              ],
            ),
          ],
        ),
      ),
    );

    expect(find.text('Alice Liddell'), findsOneWidget);
    expect(find.text('alice@wonder.example'), findsOneWidget);
    expect(richText('Curious about rabbit holes.'), findsOneWidget);
    expect(find.text('wonder.example'), findsOneWidget);

    await tester.fling(find.text('Alice Liddell'), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();

    expect(richText('Down the rabbit hole'), findsOneWidget);
    expect(richText('A reply'), findsNothing);
  });

  testWidgets('following an author adds them to the follows already there', (
    tester,
  ) async {
    final bob = 'b' * 64;
    final signer = newSigner();
    final sent = <Nip01Event>[];
    final viewer = viewerForTests(
      signer: signer,
      send: (event, {recipient}) async {
        sent.add(event);
        return true;
      },
      lookUp: (kind, pubkey) async => EventFound(
        Nip01Event(
          pubkey: signer.publicKey,
          kind: kind,
          tags: [
            ['p', bob],
          ],
          content: '',
        ),
      ),
    );
    await pumpLode(
      tester,
      ProfileScreen(pubkey: alice, viewer: viewer, source: FakeAuthors()),
    );
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();

    expect(sent.single.kind, followListKind);
    expect(sent.single.tags, [
      ['p', bob],
      ['p', alice],
    ]);
    expect(find.text('Following'), findsOne);
  });

  testWidgets('the viewer has no button to follow themselves', (tester) async {
    final signer = newSigner();
    await pumpLode(
      tester,
      ProfileScreen(
        pubkey: signer.publicKey,
        viewer: viewerForTests(signer: signer),
        source: FakeAuthors(),
      ),
    );
    expect(find.text('Follow'), findsNothing);
  });

  testWidgets('a blocked author can be unblocked, and blocked again', (
    tester,
  ) async {
    final signer = newSigner();
    final sent = <Nip01Event>[];
    final viewer = viewerForTests(
      signer: signer,
      send: (event, {recipient}) async {
        sent.add(event);
        return true;
      },
      lookUp: (kind, pubkey) async => kind == muteListKind
          ? EventFound(
              Nip01Event(
                pubkey: signer.publicKey,
                kind: kind,
                tags: [
                  ['p', alice],
                ],
                content: '',
              ),
            )
          : const EventNotFound(),
    );
    await pumpLode(
      tester,
      BlockedScreen(
        blocked: viewer.moderation.blocked,
        authors: FakeAuthors(metadata: profileOf(alice, {'name': 'Alice'})),
      ),
    );
    expect(find.text('Alice'), findsOne);

    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    expect(sent.last.tags, isEmpty);
    expect(find.text('Alice'), findsOne);

    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(sent.last.tags, [
      ['p', alice],
    ]);
  });

  testWidgets('an author with nothing on their relays says so', (tester) async {
    await pumpLode(
      tester,
      ProfileScreen(
        pubkey: alice,
        viewer: viewerForTests(),
        source: FakeAuthors(),
      ),
    );
    await tester.fling(find.byType(ProfileScreen), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();
    expect(
      find.text("No notes found on this author's relays."),
      findsOneWidget,
    );
  });
}
