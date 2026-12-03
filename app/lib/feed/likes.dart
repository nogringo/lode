import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';

import '../controller.dart';
import '../nostr/reactions.dart' as reactions;
import '../storage.dart';

typedef SendEvent = Future<bool> Function(
  Nip01Event event, {
  String? recipient,
});

/// The viewer's likes, shown at once, taken back when no relay accepts them,
/// and kept across launches.
class Likes extends Controller {
  Likes({required this.signer, required this.send, this.file});

  final NostrSigner signer;
  final SendEvent send;
  final JsonFile? file;

  /// The newest likes kept on disk; older ones show as not liked.
  static const kept = 1000;

  // By note id: the signed like, or null while it is being signed.
  final _likes = <String, Nip01Event?>{};
  final _sending = <String>{};

  bool isLiked(String noteId) => _likes.containsKey(noteId);

  /// How many likes went out, from this key.
  int get count => _likes.values.nonNulls.length;

  /// Reads the likes an earlier launch kept, if they are this key's.
  Future<void> load() async {
    final json = await file?.read();
    if (json
        case {
          'pubkey': final String pubkey,
          'likes': final Map<String, dynamic> saved,
        }
        when pubkey == signer.publicKey) {
      for (final MapEntry(key: noteId, value: raw) in saved.entries) {
        if (Nip01Event.tryFromJson(raw) case final reaction?) {
          _likes.putIfAbsent(noteId, () => reaction);
        }
      }
      update();
    }
  }

  /// False when the like could not reach any relay.
  Future<bool> like(Nip01Event note) async {
    if (isLiked(note.id) || !_sending.add(note.id)) return true;
    _likes[note.id] = null;
    update();
    try {
      final reaction = await signer.sign(
        reactions.like(note, signer.publicKey),
      );
      _likes[note.id] = reaction;
      if (await send(reaction, recipient: note.pubkey)) {
        _save();
        update();
        return true;
      }
    } catch (_) {
      // Counted as a like that did not go out.
    } finally {
      _sending.remove(note.id);
    }
    _likes.remove(note.id);
    update();
    return false;
  }

  /// False when the deletion could not reach any relay.
  Future<bool> unlike(Nip01Event note) async {
    final reaction = _likes[note.id];
    if (reaction == null || !_sending.add(note.id)) return true;
    _likes.remove(note.id);
    update();
    try {
      final deletion = await signer.sign(reactions.unlike(reaction));
      if (await send(deletion, recipient: note.pubkey)) {
        _save();
        return true;
      }
    } catch (_) {
      // Counted as a deletion that did not go out.
    } finally {
      _sending.remove(note.id);
    }
    _likes[note.id] = reaction;
    update();
    return false;
  }

  Future<bool> toggle(Nip01Event note) =>
      isLiked(note.id) ? unlike(note) : like(note);

  void _save() {
    final sent = [
      for (final MapEntry(key: noteId, value: reaction) in _likes.entries)
        if (reaction != null) (noteId, reaction),
    ]..sort((a, b) => b.$2.createdAt.compareTo(a.$2.createdAt));
    file?.write({
      'pubkey': signer.publicKey,
      'likes': {
        for (final (noteId, reaction) in sent.take(kept))
          noteId: reaction.toJson(),
      },
    }).ignore();
  }
}
