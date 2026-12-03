import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';

import '../controller.dart';
import '../nostr/reactions.dart' as reactions;

typedef SendEvent = Future<bool> Function(
  Nip01Event event, {
  String? recipient,
});

/// The viewer's likes, shown at once and taken back when no relay accepts
/// them.
class Likes extends Controller {
  Likes({required this.signer, required this.send});

  final NostrSigner signer;
  final SendEvent send;

  // By note id: the signed like, or null while it is being signed.
  final _likes = <String, Nip01Event?>{};
  final _sending = <String>{};

  bool isLiked(String noteId) => _likes.containsKey(noteId);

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
      if (await send(reaction, recipient: note.pubkey)) return true;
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
      if (await send(deletion, recipient: note.pubkey)) return true;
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
}
