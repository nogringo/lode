import 'dart:async';

import 'package:dostr_nip01/dostr_nip01.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_string_color/dostr_string_color.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../account/people_list.dart';
import '../feed/note_actions.dart';
import '../feed/note_content.dart';
import '../feed/note_pager.dart';
import '../feed/note_view.dart';
import '../l10n/app_localizations.dart';
import '../nostr/nip05.dart';
import '../nostr/profile.dart';
import '../viewer.dart';
import 'author_controller.dart';

/// An author: who they are, then their latest notes, one per screen like the
/// feed. Time spent here is not reported to the feed server.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.pubkey,
    required this.source,
    required this.viewer,
    this.profile,
  });

  final String pubkey;
  final AuthorSource source;
  final Viewer viewer;
  final Profile? profile;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _author = AuthorController(
    pubkey: widget.pubkey,
    source: widget.source,
    profile: widget.profile,
    showSensitive: widget.viewer.settings.sensitive,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_author.load());
  }

  @override
  void dispose() {
    _author.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ListenableBuilder(
            listenable: _author,
            builder: (context, _) => NotePager(
              items: _author.notes,
              viewer: widget.viewer,
              header: _Header(author: _author, viewer: widget.viewer),
              footer: _author.loading
                  ? const Center(child: CircularProgressIndicator())
                  : _author.notes.isEmpty
                  ? Center(
                      child: Text(
                        l10n.authorHasNoNotes,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    )
                  : null,
            ),
          ),
          const SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: EdgeInsets.all(4),
                child: BackButton(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.author, required this.viewer});

  final AuthorController author;
  final Viewer viewer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AuthorController(:pubkey, :profile) = author;
    final npub = Npub(pubkey).encode();
    final name = displayName(pubkey, profile);
    final color = Color(StringColor.fromHex(pubkey).argb);
    final banner = _url(profile?.banner);
    final picture = _url(profile?.picture);
    final website = _url(profile?.website, assumeHttps: true);
    return ColoredBox(
      color: Colors.black,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AspectRatio(
                aspectRatio: 3,
                child: banner == null
                    ? ColoredBox(color: color.withValues(alpha: 0.4))
                    : Image(
                        image: feedImage(context, banner),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            ColoredBox(color: color.withValues(alpha: 0.4)),
                      ),
              ),
              PositionedDirectional(
                start: 20,
                bottom: -40,
                child: CircleAvatar(
                  radius: 44,
                  backgroundColor: Colors.black,
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: color,
                    foregroundImage: picture == null
                        ? null
                        : avatarImage(context, picture, 40),
                    onForegroundImageError: picture == null ? null : (_, _) {},
                    child: Text(
                      name.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 32),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 52,
            child: pubkey == viewer.pubkey
                ? null
                : Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: 8,
                        end: 20,
                      ),
                      child: _FollowButton(
                        pubkey: pubkey,
                        follows: viewer.follows,
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AuthorName(
                  pubkey: pubkey,
                  profile: profile,
                  maxLines: 2,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (profile?.nip05 case final nip05? when author.nip05Verified)
                  Row(
                    children: [
                      Icon(
                        Icons.verified,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          nip05Label(nip05),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                _CopyableNpub(npub: npub),
                if (website != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () =>
                        openExternally(context, website, l10n.linkOpenFailed),
                    icon: const Icon(Icons.link),
                    label: Text(
                      website.host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: switch (profile) {
                Profile(:final about?, :final emojis) => FittedText(
                  content: NoteContent.of(
                    Nip01Event(
                      pubkey: pubkey,
                      kind: 1,
                      content: about,
                      tags: [
                        for (final MapEntry(:key, :value) in emojis.entries)
                          ['emoji', key, '$value'],
                      ],
                    ),
                  ),
                  fontSize: 15,
                  alignment: AlignmentDirectional.topStart,
                ),
                _ => const SizedBox.shrink(),
              },
            ),
          ),
          SafeArea(
            top: false,
            child: SizedBox(
              height: 40,
              child: author.notes.isEmpty
                  ? null
                  : const Icon(Icons.keyboard_arrow_up, color: Colors.white54),
            ),
          ),
        ],
      ),
    );
  }

  static Uri? _url(String? raw, {bool assumeHttps = false}) {
    if (raw == null) return null;
    final url = Uri.tryParse(
      assumeHttps && !raw.contains('://') ? 'https://$raw' : raw,
    );
    return url != null && url.hasScheme && url.host.isNotEmpty ? url : null;
  }
}

class _FollowButton extends StatelessWidget {
  const _FollowButton({required this.pubkey, required this.follows});

  final String pubkey;
  final PeopleList follows;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: follows,
      builder: (context, _) {
        void toggle() => warnIfUnsent(context, follows.toggle(pubkey));
        return follows.contains(pubkey)
            ? OutlinedButton(onPressed: toggle, child: Text(l10n.following))
            : FilledButton(onPressed: toggle, child: Text(l10n.follow));
      },
    );
  }
}

class _CopyableNpub extends StatefulWidget {
  const _CopyableNpub({required this.npub});

  final String npub;

  @override
  State<_CopyableNpub> createState() => _CopyableNpubState();
}

class _CopyableNpubState extends State<_CopyableNpub> {
  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.npub));
    if (!mounted) return;
    _copied?.cancel();
    setState(() {
      _copied = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _copied = null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final npub = widget.npub;
    return Row(
      children: [
        Flexible(
          child: Text(
            '${npub.substring(0, 12)}...${npub.substring(npub.length - 6)}',
            style: const TextStyle(color: Colors.white54),
          ),
        ),
        IconButton(
          tooltip: AppLocalizations.of(context).copy,
          onPressed: _copy,
          icon: Icon(
            _copied == null ? Icons.copy : Icons.check,
            color: Colors.white54,
            size: 18,
          ),
        ),
      ],
    );
  }
}
