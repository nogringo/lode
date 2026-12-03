import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/note_content.dart';
import 'package:lode/nostr/profile.dart';

NoteContent content(
  String text, {
  int kind = 1,
  List<List<String>> tags = const [],
}) => NoteContent.of(
  Nip01Event(pubkey: 'a' * 64, kind: kind, tags: tags, content: text),
);

void main() {
  test('media links leave the text and become media, other links stay', () {
    final note = content(
      'Sunrise https://cdn.example/a.jpg. More at https://blog.example/post',
    );
    expect(note.plainText, 'Sunrise . More at blog.example/post');
    expect(note.media.single.url.toString(), 'https://cdn.example/a.jpg');
    expect(note.media.single.type, MediaType.image);
  });

  test('other links lose their scheme, keep the punctuation after them', () {
    final note = content(
      'Read https://www.blog.example/2026/12/post/. Or (https://x.example)',
    );
    expect(note.plainText, 'Read blog.example/2026/12/post. Or (x.example)');
    final link = note.parts[1] as WebLink;
    expect(link.url.toString(), 'https://www.blog.example/2026/12/post/');
    expect((note.parts[2] as PlainText).text, '. Or (');
  });

  test('a long link shows its first 40 characters', () {
    final link =
        content('https://example.org/${'a' * 60}?utm_source=x').parts.single
            as WebLink;
    expect(link.label, 'example.org/${'a' * 28}...');
    expect(link.url.query, 'utm_source=x');
  });

  test('imeta tags type links that have no extension and give their shape', () {
    final note = content(
      'https://blossom.example/abc',
      tags: [
        [
          'imeta',
          'url https://blossom.example/abc',
          'm video/mp4',
          'dim 1080x1920',
          'image https://blossom.example/abc.jpg',
        ],
      ],
    );
    final video = note.media.single;
    expect(video.type, MediaType.video);
    expect(video.aspectRatio, closeTo(0.5625, 1e-9));
    expect(video.poster.toString(), 'https://blossom.example/abc.jpg');
    expect(note.parts, isEmpty);
  });

  test('a YouTube link leaves the text and shows its thumbnail', () {
    final note = content('Watch on YouTube - https://youtu.be/JJdBnDCNzdU');
    expect(note.plainText, 'Watch on YouTube -');
    final video = note.media.single;
    expect(video.type, MediaType.youTube);
    expect(video.url.toString(), 'https://youtu.be/JJdBnDCNzdU');
    expect(
      video.poster.toString(),
      'https://i.ytimg.com/vi/JJdBnDCNzdU/maxresdefault.jpg',
    );
  });

  test('every form of YouTube link is a video, other YouTube links stay', () {
    for (final link in [
      'https://www.youtube.com/watch?v=JJdBnDCNzdU&t=42',
      'https://m.youtube.com/watch?v=JJdBnDCNzdU',
      'https://music.youtube.com/watch?v=JJdBnDCNzdU',
      'https://youtube.com/shorts/JJdBnDCNzdU?feature=share',
      'https://www.youtube.com/live/JJdBnDCNzdU',
      'https://www.youtube-nocookie.com/embed/JJdBnDCNzdU',
      'https://youtu.be/JJdBnDCNzdU?si=x1',
    ]) {
      final poster = content(link).media.single.poster!;
      expect(poster.pathSegments[1], 'JJdBnDCNzdU', reason: link);
    }
    for (final link in [
      'https://www.youtube.com/@channel',
      'https://www.youtube.com/watch?v=short',
      'https://notyoutube.com/watch?v=JJdBnDCNzdU',
    ]) {
      expect(content(link).media, isEmpty, reason: link);
    }
  });

  test('a Short shows its upright still, then the others YouTube has', () {
    final poster = content('https://youtube.com/shorts/JJdBnDCNzdU')
        .media
        .single
        .poster!;
    expect(poster.toString(), 'https://i.ytimg.com/vi/JJdBnDCNzdU/oar2.jpg');
    final wide = nextYouTubePoster(poster)!;
    expect(wide.pathSegments.last, 'maxresdefault.jpg');
    final small = nextYouTubePoster(wide)!;
    expect(
      small.toString(),
      'https://i.ytimg.com/vi/JJdBnDCNzdU/hqdefault.jpg',
    );
    expect(nextYouTubePoster(small), isNull);
  });

  test('a picture note takes its images from imeta alone', () {
    final note = content(
      'Morning walk',
      kind: 20,
      tags: [
        ['imeta', 'url https://cdn.example/1', 'm image/webp'],
        ['imeta', 'url https://cdn.example/2', 'm image/webp'],
      ],
    );
    expect(note.media.map((m) => m.url.toString()), [
      'https://cdn.example/1',
      'https://cdn.example/2',
    ]);
    expect(note.plainText, 'Morning walk');
  });

  test(
    'profile references shorten, event references go until quotes are drawn',
    () {
      final npub = 'npub1${'q' * 58}';
      final note = content('cc nostr:$npub see nostr:note1${'z' * 58}');
      expect(note.plainText, 'cc @${npub.substring(0, 12)}... see');
      final carol = Npub('c' * 64).encode();
      final nprofile = Nprofile(
        pubkey: 'c' * 64,
        relays: ['wss://relay.example'],
      ).encode();
      expect(
        content('cc nostr:$nprofile').plainText,
        'cc @${carol.substring(0, 12)}...',
      );
    },
  );

  test('profile references read as the names the page knows', () {
    final bob = 'b' * 64;
    final carol = 'c' * 64;
    final npub = Npub(bob).encode();
    final nprofile = Nprofile(
      pubkey: carol,
      relays: ['wss://relay.example'],
    ).encode();
    final note = NoteContent.of(
      Nip01Event(
        pubkey: 'a' * 64,
        kind: 1,
        content: 'gm nostr:$npub and nostr:$nprofile',
      ),
      mentioned: {
        bob: const Profile(name: 'Bob'),
        carol: const Profile(name: 'Carol'),
      },
    );
    expect(note.plainText, 'gm @Bob and @Carol');
    expect(
      NoteContent.of(
        Nip01Event(pubkey: 'a' * 64, kind: 1, content: 'gm nostr:$npub'),
        mentioned: {
          bob: Profile(
            name: 'Bob :linux:',
            emojis: {'linux': Uri.parse('https://emoji.example/linux.png')},
          ),
        },
      ).plainText,
      'gm @Bob',
    );
    expect(
      mentionedPubkeys(
        Nip01Event(
          pubkey: 'a' * 64,
          kind: 1,
          content: 'nostr:$npub nostr:$nprofile nostr:$npub',
        ),
      ),
      {bob, carol},
    );
  });

  test('a bridged post names the real keys its tags list', () {
    final unsigned = 'd' * 64;
    final sara = 'e' * 64;
    final shown = Npub(unsigned).encode();
    Nip01Event post({required bool bridged}) => Nip01Event(
      pubkey: 'a' * 64,
      kind: 1,
      tags: [
        ['p', unsigned],
        ['p', sara],
        if (bridged)
          [
            'proxy',
            'https://mastodon.example/users/a/statuses/1',
            'activitypub',
          ],
      ],
      content: 'nostr:$shown : hi',
    );
    final mentioned = {sara: const Profile(name: 'Sara')};
    expect(mentionedPubkeys(post(bridged: true)), {sara});
    expect(
      NoteContent.of(post(bridged: true), mentioned: mentioned).plainText,
      '@Sara : hi',
    );
    expect(mentionedPubkeys(post(bridged: false)), {unsigned});
    expect(
      NoteContent.of(post(bridged: false), mentioned: mentioned).plainText,
      '@${shown.substring(0, 12)}... : hi',
    );
  });

  test(
    'custom emoji with a tag become images, unknown shortcodes stay text',
    () {
      final note = content(
        'おはよう:blob_hello: :unknown:',
        tags: [
          ['emoji', 'blob_hello', 'https://emoji.example/hello.png'],
        ],
      );
      expect(note.parts, hasLength(3));
      expect(
        (note.parts[1] as CustomEmoji).url.toString(),
        'https://emoji.example/hello.png',
      );
      expect((note.parts[2] as PlainText).text, ' :unknown:');
    },
  );

  test('an article shows its title, summary and cover', () {
    final note = content(
      '# Long body',
      kind: 30023,
      tags: [
        ['title', 'On ranking'],
        ['summary', 'Why the feed learns.'],
        ['image', 'https://cdn.example/cover.png'],
      ],
    );
    expect(note.title, 'On ranking');
    expect(note.plainText, 'Why the feed learns.');
    expect(note.media.single.url.toString(), 'https://cdn.example/cover.png');
  });

  group('an article without summary', () {
    String excerpt(String markdown) => content(markdown, kind: 30023).plainText;

    test('shows its first two paragraphs without markup', () {
      expect(
        excerpt(
          '# Weekly\n\n'
          '📰 **In this week\'s issue:**\n\n'
          '> A _quoted_ line with `code`, ~~gone~~ and *emphasis*.\n\n'
          'A third paragraph.',
        ),
        '📰 In this week\'s issue:\n\n'
        'A quoted line with code, gone and emphasis.',
      );
    });

    test('keeps the text of links and drops rules and tables', () {
      expect(
        excerpt(
          'Read [the post](https://blog.example/p) or <https://a.example>.\n\n'
          '---\n\n'
          '| a | b |\n|---|---|\n| 1 | 2 |\n\n'
          'Last.',
        ),
        'Read the post or a.example.\n\nLast.',
      );
    });

    test('turns images into media, even inside a link', () {
      final note = content(
        '[![Gallery](https://i.example/a.png "cover")](https://x.example)\n'
        'Text ![](https://blossom.example/abc).',
        kind: 30023,
      );
      expect(note.plainText, 'Text .');
      expect(note.media.single.url.toString(), 'https://i.example/a.png');
    });

    test('skips code blocks, even with blank lines inside', () {
      expect(
        excerpt('```\nfirst\n\nsecond\n```\n\nAfter the code.'),
        'After the code.',
      );
    });

    test('turns bullets, line breaks, escapes and entities into text', () {
      expect(
        excerpt('* Sats: 137k<br>Fees &amp; tips\n- 1\\. not a *list*'),
        '• Sats: 137k\nFees & tips\n• 1. not a list',
      );
    });

    test('leaves markers that are not around a word', () {
      expect(
        excerpt('bulls**t, snake_case_name, 2 * 3 * 4 and #nostr'),
        'bulls**t, snake_case_name, 2 * 3 * 4 and #nostr',
      );
    });
  });

  test('an article summary loses its markup too', () {
    final note = content(
      '',
      kind: 30023,
      tags: [
        ['summary', 'The **short** version'],
      ],
    );
    expect(note.plainText, 'The short version');
  });

  group('a short note', () {
    test('loses its bold, links, code and heading marks', () {
      expect(
        content(
          '### DCX Message ###\n'
          '📰 **In this week\'s issue:**\n'
          'See [the report](https://example.org/r) and `man jail`.',
        ).plainText,
        'DCX Message\n'
        '📰 In this week\'s issue:\n'
        'See the report and man jail.',
      );
    });

    test('keeps single asterisks and underscores, quotes and lists', () {
      const text =
          '*looks closer* ¯\\_(ツ)_/¯ _not italic_ 2**10\n'
          '> be me\n'
          '- item\n'
          '~~~~~~\n'
          '#nostr';
      expect(content(text).plainText, text);
    });

    test(
      'keeps stars that are not bold and the blank line after a heading',
      () {
        expect(
          content('*** Moving to @cosplaybot ***\n## Explore Jaipur\n\nText')
              .plainText,
          '*** Moving to @cosplaybot ***\nExplore Jaipur\n\nText',
        );
      },
    );

    test('shows a Markdown image as media', () {
      final note = content('Look ![a cat](https://cdn.example/cat.jpg)');
      expect(note.plainText, 'Look');
      expect(note.media.single.url.toString(), 'https://cdn.example/cat.jpg');
    });

    test('written in HTML reads as text', () {
      expect(
        content(
          '<strong>Testing</strong>\n\n<blockquote>Lorem ipsum</blockquote>',
        ).plainText,
        'Testing\n\nLorem ipsum',
      );
      expect(
        content(
          '<p>Ein Druck auf der Brust, pl&ouml;tzlich &#8211; was tun?</p>'
          '<p><span class="x">Zweiter</span> Absatz<br />Zeile &amp;lt;</p>'
          '<ul><li>eins</li><li>zwei</li></ul>',
        ).plainText,
        'Ein Druck auf der Brust, plo\u0308tzlich \u2013 was tun?\n\n'
        'Zweiter Absatz\nZeile &lt;\n\n'
        '• eins\n• zwei',
      );
    });

    test('in HTML keeps its pictures as media and the text of links', () {
      final note = content(
        "<b>Kotlin</b> <a href='https://github.com/k'>Github</a>"
        '<p style="float: right"><img alt="x" src="https://i.example/a.jpg">'
        '</p><img src=x onerror=alert(1)>',
      );
      expect(note.plainText, 'Kotlin Github');
      expect(note.media.single.url.toString(), 'https://i.example/a.jpg');
    });

    test('in HTML cut short loses the tag it was cut in', () {
      expect(
        content(
          '<b>ETF outflows</b>\n<p>&bdquo;Record&ldquo; month <img alt="x" src="\n'
          'Read more',
        ).plainText,
        'ETF outflows\n„Record“ month\nRead more',
      );
    });

    test('that only names tags, or holds them in code, keeps them', () {
      const names = 'The <b> tag, used for "Bring attention".\nAnd <s> too.';
      expect(content(names).plainText, names);
      const code =
          '```\necho "<div><img src=\\"\$el\\"/></div>"\n```\n'
          '<b>Bold</b> and `<i>x</i>`';
      expect(
        content(code).plainText,
        '```\necho "<div><img src=\\"\$el\\"/></div>"\n```\n'
        'Bold and <i>x</i>',
      );
    });
  });

  test('a highlight is marked as one', () {
    expect(content('a quoted passage', kind: 9802).isHighlight, isTrue);
  });
}
