import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/note_content.dart';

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
    expect(note.plainText, 'Sunrise . More at https://blog.example/post');
    expect(note.media.single.url.toString(), 'https://cdn.example/a.jpg');
    expect(note.media.single.type, MediaType.image);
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
    },
  );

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

  test('a highlight is marked as one', () {
    expect(content('a quoted passage', kind: 9802).isHighlight, isTrue);
  });
}
