import 'package:material_ui/material_ui.dart';

import '../identity.dart';
import '../l10n/app_localizations.dart';
import '../profile/author_controller.dart';
import '../settings.dart';
import '../viewer.dart';
import 'backup_screen.dart';
import 'blocked_screen.dart';
import 'restore_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.viewer,
    required this.identity,
    required this.authors,
  });

  final Viewer viewer;
  final Identity identity;
  final AuthorSource authors;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = viewer.settings;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          children: [
            SwitchListTile(
              title: Text(l10n.sensitiveContent),
              subtitle: Text(l10n.sensitiveContentHint),
              value: settings.sensitive,
              onChanged: (value) => settings.sensitive = value,
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: Text(l10n.blockedAuthors),
              subtitle: Text(l10n.blockedAuthorsHint),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => BlockedScreen(
                    blocked: viewer.moderation.blocked,
                    authors: authors,
                  ),
                ),
              ),
            ),
            const Divider(),
            ListTile(
              title: Text(
                l10n.yourKey,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.key),
              title: Text(l10n.backUpKey),
              subtitle: Text(
                settings.backedUp ? l10n.keyBackedUp : l10n.keyNotBackedUp,
              ),
              onTap: () => openBackup(context, identity, settings),
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: Text(l10n.restoreKey),
              subtitle: Text(l10n.restoreKeyHint),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) =>
                      RestoreScreen(identity: identity, settings: settings),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> openBackup(
  BuildContext context,
  Identity identity,
  Settings settings,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => BackupScreen(identity: identity, settings: settings),
  ),
);

/// Shown once the viewer has something to lose: a few likes on a key that
/// lives only on this phone (see docs/cold-start.md).
class BackupSuggestion extends StatelessWidget {
  const BackupSuggestion({super.key, required this.onBackUp});

  final VoidCallback onBackUp;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.backupSuggestionTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(l10n.backupSuggestionBody),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.later),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onBackUp();
                  },
                  child: Text(l10n.backUp),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
