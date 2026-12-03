import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:material_ui/material_ui.dart';

import '../feed/note_actions.dart';
import '../feed/note_view.dart';
import '../l10n/app_localizations.dart';
import '../nostr/profile.dart';
import '../profile/author_controller.dart';
import 'people_list.dart';

/// The authors the viewer blocks, to unblock them.
class BlockedScreen extends StatefulWidget {
  const BlockedScreen({
    super.key,
    required this.blocked,
    required this.authors,
  });

  final PeopleList blocked;
  final AuthorSource authors;

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  // An author stays listed once unblocked, so the unblock can be taken back.
  final _shown = <String>[];

  @override
  void initState() {
    super.initState();
    widget.blocked.load().ignore();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.blockedAuthors)),
      body: ListenableBuilder(
        listenable: widget.blocked,
        builder: (context, _) {
          for (final pubkey in widget.blocked.people) {
            if (!_shown.contains(pubkey)) _shown.add(pubkey);
          }
          if (_shown.isEmpty) {
            return Center(child: Text(l10n.noBlockedAuthors));
          }
          return ListView(
            children: [
              for (final pubkey in _shown)
                _BlockedAuthor(
                  key: ValueKey(pubkey),
                  pubkey: pubkey,
                  blocked: widget.blocked,
                  authors: widget.authors,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _BlockedAuthor extends StatefulWidget {
  const _BlockedAuthor({
    super.key,
    required this.pubkey,
    required this.blocked,
    required this.authors,
  });

  final String pubkey;
  final PeopleList blocked;
  final AuthorSource authors;

  @override
  State<_BlockedAuthor> createState() => _BlockedAuthorState();
}

class _BlockedAuthorState extends State<_BlockedAuthor> {
  late final Future<Nip01Event?> _metadata = widget.authors.metadataOf(
    widget.pubkey,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final _BlockedAuthor(:pubkey, :blocked) = widget;
    return FutureBuilder(
      future: _metadata,
      builder: (context, snapshot) {
        final profile = switch (snapshot.data) {
          final event? => Profile.tryFromEvent(event),
          null => null,
        };
        return ListTile(
          leading: AuthorAvatar(pubkey: pubkey, profile: profile),
          title: Text(
            displayName(pubkey, profile),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: TextButton(
            onPressed: () => warnIfUnsent(context, blocked.toggle(pubkey)),
            child: Text(
              blocked.contains(pubkey) ? l10n.unblockShort : l10n.blockShort,
            ),
          ),
        );
      },
    );
  }
}
