import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';

/// Shown when the phone holds a key Lode cannot read. A new key would lose
/// the viewer's account for good, so it waits for them to choose it.
class UnreadableKeyScreen extends StatefulWidget {
  const UnreadableKeyScreen({
    super.key,
    required this.retry,
    required this.startOver,
  });

  /// Each completes with true once the app opened with a key.
  final Future<bool> Function() retry;
  final Future<bool> Function() startOver;

  @override
  State<UnreadableKeyScreen> createState() => _UnreadableKeyScreenState();
}

class _UnreadableKeyScreenState extends State<UnreadableKeyScreen> {
  bool _trying = false;
  bool _failed = false;

  Future<void> _attempt(Future<bool> Function() attempt) async {
    setState(() {
      _trying = true;
      _failed = false;
    });
    final opened = await attempt();
    if (opened || !mounted) return;
    setState(() {
      _trying = false;
      _failed = true;
    });
  }

  Future<void> _startOver() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.startOverTitle),
        content: Text(l10n.startOverBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.startOverConfirm),
          ),
        ],
      ),
    );
    if (confirmed == true) await _attempt(widget.startOver);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.key_off, size: 48),
              const SizedBox(height: 16),
              Text(
                l10n.keyUnreadableTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(l10n.keyUnreadableBody, textAlign: TextAlign.center),
              if (_failed) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.keyUnreadableAgain,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _trying ? null : () => _attempt(widget.retry),
                child: Text(l10n.retry),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _trying ? null : _startOver,
                child: Text(l10n.startOver),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
