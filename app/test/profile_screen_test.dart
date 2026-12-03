import 'package:flutter_test/flutter_test.dart';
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
        likes: likesThatGoOut(),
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

  testWidgets('an author with nothing on their relays says so', (tester) async {
    await pumpLode(
      tester,
      ProfileScreen(
        pubkey: alice,
        likes: likesThatGoOut(),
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
