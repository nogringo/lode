import 'package:dostr_nip01/dostr_nip01.dart';

const reportKind = 1984;

/// The report types of NIP-56: their names go out as the spec spells them.
enum ReportReason {
  spam,
  nudity,
  profanity,
  illegal,
  impersonation,
  malware,
  other,
}

/// A NIP-56 report of [note] for [reason], by [pubkey].
Nip01Event report(Nip01Event note, ReportReason reason, String pubkey) =>
    Nip01Event(
      pubkey: pubkey,
      kind: reportKind,
      tags: [
        ['e', note.id, reason.name],
        ['p', note.pubkey],
      ],
      content: '',
    );
