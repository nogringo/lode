import 'package:material_ui/material_ui.dart';

import '../account/settings_screen.dart';
import '../api/lode_api.dart';
import '../l10n/app_localizations.dart';
import '../profile/author_controller.dart';
import '../profile/profile_screen.dart';
import '../settings.dart';
import 'feed_controller.dart';
import 'likes.dart';
import 'note_pager.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    required this.controller,
    required this.likes,
    required this.settings,
    required this.authors,
  });

  final FeedController controller;
  final Likes likes;
  final Settings settings;
  final AuthorSource authors;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  late final AppLifecycleListener _lifecycle;

  FeedController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => controller.onHidden(),
      onShow: controller.onShown,
    );
    controller.loadMore();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  // Time in the settings says nothing about the note under them.
  Future<void> _openSettings() async {
    controller.onHidden();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SettingsScreen(settings: widget.settings),
      ),
    );
    if (mounted) controller.onShown();
  }

  void _openAuthor(FeedItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ProfileScreen(
          pubkey: item.event.pubkey,
          profile: item.profile,
          source: widget.authors,
          likes: widget.likes,
          showSensitive: widget.settings.sensitive,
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
                likes: widget.likes,
                footer: _Status(controller: controller),
                onPageShown: controller.onPageShown,
                onAuthorTap: _openAuthor,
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
