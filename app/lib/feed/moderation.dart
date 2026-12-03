import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_signer/dostr_signer.dart';

import '../account/people_list.dart';
import '../controller.dart';
import '../nostr/reports.dart' as reports;
import '../nostr/send.dart';

/// Why a note no longer shows.
enum Hidden { dismissed, reported, authorBlocked }

/// The notes the viewer hid, and the authors they block (NIP-51 mute list),
/// whose notes never show.
class Moderation extends Controller {
  Moderation({
    required this.blocked,
    required this.signer,
    required this.send,
  }) {
    blocked.addListener(update);
  }

  final PeopleList blocked;
  final NostrSigner signer;
  final SendEvent send;

  // Kept for this launch only: the feed server never offers a viewed note again.
  final _notes = <String, Hidden>{};

  Hidden? hidden(Nip01Event note) =>
      blocked.contains(note.pubkey) ? Hidden.authorBlocked : _notes[note.id];

  /// The viewer is not interested in [note].
  void dismiss(Nip01Event note) {
    _notes[note.id] = Hidden.dismissed;
    update();
  }

  /// Hides [note] at once. False when the report reached no relay: the note
  /// shows again.
  Future<bool> report(Nip01Event note, reports.ReportReason reason) async {
    _notes[note.id] = Hidden.reported;
    update();
    try {
      final report = await signer.sign(
        reports.report(note, reason, signer.publicKey),
      );
      if (await send(report)) return true;
    } catch (_) {
      // Counted as a report that did not go out.
    }
    _notes.remove(note.id);
    update();
    return false;
  }

  @override
  void dispose() {
    blocked.removeListener(update);
    super.dispose();
  }
}
