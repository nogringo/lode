import 'package:material_ui/material_ui.dart';

import '../account/settings_screen.dart';
import '../api/lode_api.dart';
import '../identity.dart';
import '../l10n/app_localizations.dart';
import '../profile/author_controller.dart';
import '../profile/profile_screen.dart';
import '../viewer.dart';
import 'feed_controller.dart';
import 'note_pager.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    required this.controller,
    required this.viewer,
    required this.identity,
    required this.authors,
  });

  final FeedController controller;
  final Viewer viewer;
  final Identity identity;
  final AuthorSource authors;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  late final AppLifecycleListener _lifecycle;

  static const _likesBeforeBackup = 3;

  FeedController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => controller.onHidden(),
      onShow: controller.onShown,
    );
    widget.viewer.likes.addListener(_suggestBackup);
    controller.loadMore();
  }

  @override
  void dispose() {
    widget.viewer.likes.removeListener(_suggestBackup);
    _lifecycle.dispose();
    super.dispose();
  }

  void _suggestBackup() {
    final FeedScreen(viewer: Viewer(:likes, :settings), :identity) = widget;
    if (!mounted ||
        likes.count < _likesBeforeBackup ||
        settings.backupOffered ||
        settings.backedUp) {
      return;
    }
    settings.backupOffered = true;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => BackupSuggestion(
        onBackUp: () => openBackup(this.context, identity, settings),
      ),
    );
  }

  // Time in the settings says nothing about the note under them.
  Future<void> _openSettings() async {
    controller.onHidden();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SettingsScreen(
          viewer: widget.viewer,
          identity: widget.identity,
          authors: widget.authors,
        ),
      ),
    );
    if (mounted) controller.onShown();
  }

  void _openAuthor(FeedItem item) {
    controller.onProfileOpened(item);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ProfileScreen(
          pubkey: item.event.pubkey,
          profile: item.profile,
          source: widget.authors,
          viewer: widget.viewer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              if (controller.items.isEmpty) {
                return _Status(controller: controller);
              }
              return NotePager(
                items: controller.items,
                viewer: widget.viewer,
                footer: _Status(controller: controller),
                onPageShown: controller.onPageShown,
                onAuthorTap: _openAuthor,
                onDismiss: controller.dismiss,
                onShared: controller.onShared,
                onVideoPlayed: controller.onVideoPlayed,
              );
            },
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: IconButton(
                  tooltip: AppLocalizations.of(context).settings,
                  onPressed: _openSettings,
                  icon: const Icon(
                    Icons.tune,
                    color: Colors.white,
                    shadows: [Shadow(blurRadius: 8)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What stands where there is no note: loading, an error, or nothing new.
class _Status extends StatelessWidget {
  const _Status({required this.controller});

  final FeedController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (controller.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = controller.error;
    final message = switch (error) {
      null => l10n.feedEmpty,
      LodeApiException(warmingUp: true) => l10n.feedWarmingUp,
      _ => l10n.feedError,
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: controller.loadMore,
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
