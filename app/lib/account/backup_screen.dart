import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_nip49/dostr_nip49.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../identity.dart';
import '../l10n/app_localizations.dart';
import '../settings.dart';
import 'keys.dart';

/// The viewer's key, locked with a password (NIP-49) or shown as is, to copy
/// outside the app.
class BackupScreen extends StatefulWidget {
  const BackupScreen({
    super.key,
    required this.identity,
    required this.settings,
    this.logN = Ncryptsec.defaultLogN,
  });

  final Identity identity;
  final Settings settings;
  final int logN;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _locking = false;
  String? _ncryptsec;
  bool _showPlain = false;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  bool get _passwordsMatch => _password.text == _confirmation.text;

  Future<void> _lock() async {
    setState(() => _locking = true);
    final ncryptsec = await lockKey(
      widget.identity.privateKey,
      _password.text,
      logN: widget.logN,
    );
    if (!mounted) return;
    setState(() {
      _locking = false;
      _ncryptsec = ncryptsec;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ncryptsec = _ncryptsec;
    final canLock = !_locking && _password.text.isNotEmpty && _passwordsMatch;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.backUpKey)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l10n.backupIntro),
          const SizedBox(height: 12),
          Text(l10n.backupPasswordIntro),
          const SizedBox(height: 20),
          TextField(
            controller: _password,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(labelText: l10n.password),
            onChanged: (_) => setState(() => _ncryptsec = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmation,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: l10n.confirmPassword,
              errorText: _confirmation.text.isEmpty || _passwordsMatch
                  ? null
                  : l10n.passwordsDiffer,
            ),
            onChanged: (_) => setState(() => _ncryptsec = null),
          ),
          const SizedBox(height: 16),
          if (ncryptsec == null)
            FilledButton(
              onPressed: canLock ? _lock : null,
              child: _locking
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.lockKey),
            )
          else
            _KeyToCopy(
              label: l10n.lockedKey,
              value: ncryptsec,
              onCopied: () => widget.settings.backedUp = true,
            ),
          const Divider(height: 48),
          Text(
            l10n.plainKeyTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(l10n.plainKeyWarning),
          const SizedBox(height: 12),
          if (_showPlain)
            _KeyToCopy(
              label: 'nsec',
              value: Nsec(widget.identity.privateKey).encode(),
              onCopied: () => widget.settings.backedUp = true,
            )
          else
            OutlinedButton(
              onPressed: () => setState(() => _showPlain = true),
              child: Text(l10n.showKey),
            ),
        ],
      ),
    );
  }
}

class _KeyToCopy extends StatefulWidget {
  const _KeyToCopy({
    required this.label,
    required this.value,
    required this.onCopied,
  });

  final String label;
  final String value;
  final VoidCallback onCopied;

  @override
  State<_KeyToCopy> createState() => _KeyToCopyState();
}

class _KeyToCopyState extends State<_KeyToCopy> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    widget.onCopied();
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        SelectableText(
          widget.value,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _copy,
          icon: Icon(_copied ? Icons.check : Icons.copy),
          label: Text(l10n.copy),
        ),
      ],
    );
  }
}
