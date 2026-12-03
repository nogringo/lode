import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lode/nostr/notes.dart';

Nip01Event note(
  String content, {
  int kind = 1,
  List<List<String>> tags = const [],
}) => Nip01Event(pubkey: 'a' * 64, kind: kind, tags: tags, content: content);

void main() {
  final parent = 'b' * 64;

  test('replies are told apart from notes that only mention another', () {
    expect(isReply(note('top level')), isFalse);
    expect(
      isReply(
        note(
          'marked',
          tags: [
            ['e', parent, '', 'reply'],
          ],
        ),
      ),
      isTrue,
    );
    expect(
      isReply(
        note(
          'root only',
          tags: [
            ['e', parent, '', 'root'],
          ],
        ),
      ),
      isTrue,
    );
    expect(
      isReply(
        note(
          'positional',
          tags: [
            ['e', parent],
          ],
        ),
      ),
      isTrue,
    );
    expect(
      isReply(
        note(
          'mention',
          tags: [
            ['e', parent, '', 'mention'],
          ],
        ),
      ),
      isFalse,
    );
    expect(
      isReply(
        note(
          'not a note',
          kind: 30023,
          tags: [
            ['e', parent],
          ],
        ),
      ),
      isFalse,
    );
  });

  test('sensitive content is what the feed server calls sensitive', () {
    expect(isMarkedSensitive(note('a sunset')), isFalse);
    expect(
      isMarkedSensitive(
        note(
          'x',
          tags: [
            ['content-warning', 'nudity'],
          ],
        ),
      ),
      isTrue,
    );
    expect(
      isMarkedSensitive(
        note(
          'x',
          tags: [
            ['L', 'content-warning'],
          ],
        ),
      ),
      isTrue,
    );
    expect(
      isMarkedSensitive(
        note(
          'x',
          tags: [
            ['t', 'NSFW'],
          ],
        ),
      ),
      isTrue,
    );
    expect(isMarkedSensitive(note('late night #Nsfw')), isTrue);
    expect(isMarkedSensitive(note('🔞 inside')), isTrue);
    expect(isMarkedSensitive(note('#nsfwish is not a topic')), isFalse);
  });
}
