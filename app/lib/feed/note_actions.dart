import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import '../nostr/nostr_client.dart' show relayHints;
import '../nostr/profile.dart';
import '../nostr/reports.dart';
import '../viewer.dart';
import 'feed_controller.dart';
import 'moderation.dart';

/// The heart of a note, its share button and its menu.
class NoteActions extends StatelessWidget {
  const NoteActions({
    super.key,
    required this.item,
    required this.viewer,
    this.onDismiss,
    this.onShared,
  });

  final FeedItem item;
  final Viewer viewer;

  /// Offered in the menu when set: the viewer is not interested.
  final ValueChanged<FeedItem>? onDismiss;

  final ValueChanged<FeedItem>? onShared;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final likes = viewer.likes;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListenableBuilder(
          listenable: likes,
          builder: (context, _) {
            final liked = likes.isLiked(item.event.id);
            return IconButton(
              tooltip: l10n.like,
              onPressed: () => warnIfUnsent(context, likes.toggle(item.event)),
              icon: Icon(
                liked ? Icons.favorite : Icons.favorite_border,
                color: liked ? Colors.redAccent : Colors.white,
                size: 30,
              ),
            );
          },
        ),
        Builder(
          builder: (context) => IconButton(
            tooltip: l10n.share,
            onPressed: () async {
              if (await shareNote(context, item.event)) onShared?.call(item);
            },
            icon: Icon(Icons.adaptive.share, color: Colors.white),
          ),
        ),
        IconButton(
          tooltip: l10n.moreActions,
          onPressed: () =>
              showNoteMenu(context, item, viewer, onDismiss: onDismiss),
          icon: const Icon(Icons.more_vert, color: Colors.white),
        ),
      ],
    );
  }
}

/// What the viewer can do about [item] besides liking and sharing it.
Future<void> showNoteMenu(
  BuildContext context,
  FeedItem item,
  Viewer viewer, {
  ValueChanged<FeedItem>? onDismiss,
}) {
  final l10n = AppLocalizations.of(context);
  final pubkey = item.event.pubkey;
  final name = displayName(pubkey, item.profile);
  final blocked = viewer.moderation.blocked;
  final isBlocked = blocked.contains(pubkey);
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheet) {
      void then(VoidCallback action) {
        Navigator.of(sheet).pop();
        action();
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onDismiss != null)
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: Text(l10n.notInterested),
                onTap: () => then(() => onDismiss(item)),
              ),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: Text(l10n.report),
              onTap: () => then(() => _report(context, item, viewer)),
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: Text(isBlocked ? l10n.unblock(name) : l10n.block(name)),
              onTap: () => then(
                () => warnIfUnsent(
                  context,
                  isBlocked ? blocked.remove(pubkey) : blocked.add(pubkey),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _report(BuildContext context, FeedItem item, Viewer viewer) async {
  final l10n = AppLocalizations.of(context);
  final reason = await showModalBottomSheet<ReportReason>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
              child: Text(
                l10n.reportTitle,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
            ),
            for (final reason in ReportReason.values)
              ListTile(
                title: Text(_reasonLabel(l10n, reason)),
                onTap: () => Navigator.of(sheet).pop(reason),
              ),
          ],
        ),
      ),
    ),
  );
  if (reason == null || !context.mounted) return;
  await warnIfUnsent(context, viewer.moderation.report(item.event, reason));
}

String _reasonLabel(AppLocalizations l10n, ReportReason reason) =>
    switch (reason) {
      ReportReason.spam => l10n.reportSpam,
      ReportReason.nudity => l10n.reportNudity,
      ReportReason.profanity => l10n.reportProfanity,
      ReportReason.illegal => l10n.reportIllegal,
      ReportReason.impersonation => l10n.reportImpersonation,
      ReportReason.malware => l10n.reportMalware,
      ReportReason.other => l10n.reportOther,
    };

/// What stands in place of a note the viewer hid.
class HiddenNote extends StatelessWidget {
  const HiddenNote({
    super.key,
    required this.item,
    required this.why,
    required this.viewer,
  });

  final FeedItem item;
  final Hidden why;
  final Viewer viewer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pubkey = item.event.pubkey;
    final name = displayName(pubkey, item.profile);
    final blocked = viewer.moderation.blocked;
    final (icon, message, action) = switch (why) {
      Hidden.dismissed => (
        Icons.visibility_off_outlined,
        l10n.dismissedNote,
        null,
      ),
      Hidden.reported => (
        Icons.flag_outlined,
        l10n.reportedNote,
        (l10n.block(name), () => blocked.add(pubkey)),
      ),
      Hidden.authorBlocked => (
        Icons.block,
        l10n.blockedAuthor(name),
        (l10n.undo, () => blocked.remove(pubkey)),
      ),
    };
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white54, size: 48),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              if (action case (final label, final run)) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => warnIfUnsent(context, run()),
                  child: Text(label),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A link to [note] that opens in a browser, and holds what a Nostr app
/// needs to find it (NIP-19).
Uri noteLink(Nip01Event note) {
  final reference =
      note.naddr(relays: relayHints) ?? note.nevent(relays: relayHints);
  return Uri.https('njump.me', '/${reference.encode()}');
}

/// Opens the system share sheet with [note]'s link, from the button that
/// [context] belongs to. False when the viewer closed it without sharing.
Future<bool> shareNote(BuildContext context, Nip01Event note) async {
  final box = context.findRenderObject() as RenderBox?;
  final result = await SharePlus.instance.share(
    ShareParams(
      uri: noteLink(note),
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
  return result.status != ShareResultStatus.dismissed;
}

/// The screen already shows what [sending] changes: a message says so only
/// when it reached no relay, and the change goes back.
Future<void> warnIfUnsent(BuildContext context, Future<bool> sending) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(context).nostrUnreachable;
  if (!await sending) messenger.showSnackBar(SnackBar(content: Text(failed)));
}
