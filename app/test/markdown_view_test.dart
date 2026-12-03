import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/article/markdown_view.dart';
import 'package:lode/nostr/profile.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('an article shows its structure, not its markup', (tester) async {
    await pumpLode(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: MarkdownView(
            markdown: '''
# The title

A paragraph with **bold**, *slanted* and `code`,
over two lines.

> A quote

3. third
4. fourth

- [x] done

```
let x = 1;
```

| Kind | Name |
| ---- | ---- |
| 1 | note |

Read [the spec](https://nips.example/23) &amp; more.
''',
          ),
        ),
      ),
    );

    expect(richText('The title'), findsOneWidget);
    expect(
      richText('A paragraph with bold, slanted and code, over two lines.'),
      findsOneWidget,
    );
    expect(richText('A quote'), findsOneWidget);
    expect(find.text('3.'), findsOneWidget);
    expect(find.text('4.'), findsOneWidget);
    expect(richText('☑ done'), findsOneWidget);
    expect(find.text('let x = 1;'), findsOneWidget);
    expect(richText('note'), findsOneWidget);
    expect(richText('Read the spec & more.'), findsOneWidget);
    expect(richText('**'), findsNothing);
    expect(richText('#'), findsNothing);
  });

  testWidgets('Nostr references read as names, not codes', (tester) async {
    final bob = 'b' * 64;
    await pumpLode(
      tester,
      Scaffold(
        body: MarkdownView(
          markdown:
              'Thanks nostr:npub1sg6plzptd64u62a878hep2kev88swjh3tw00gjsfl8f237lmu63q0uf63m and nostr:${Npub(bob).encode()} for nostr:note1sg6plzptd64u62a878hep2kev88swjh3tw00gjsfl8f237lmu63q0uf63m this.',
          mentioned: {bob: const Profile(name: 'Bob')},
        ),
      ),
    );
    expect(
      richText('Thanks @npub1sg6plzp... and @Bob for  this.'),
      findsOneWidget,
    );
  });
}
