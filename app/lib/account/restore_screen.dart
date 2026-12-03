import 'package:dostr_nip49/dostr_nip49.dart';
import 'package:material_ui/material_ui.dart';

import '../identity.dart';
import '../l10n/app_localizations.dart';
import '../settings.dart';
import 'keys.dart';

/// Replaces the phone's key with one the viewer saved: an nsec, or an
/// ncryptsec and its password.
class RestoreScreen extends StatefulWidget {
  const RestoreScreen({
    super.key,
    required this.identity,
    required this.settings,
  });

  final Identity identity;
  final Settings settings;

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  final _key = TextEditingController();
  final _password = TextEditingController();
  bool _opening = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    _password.dispose();
    super.dispose();
  }

  PastedKey? get _pasted => PastedKey.tryParse(_key.text);

  Future<void> _restore(PastedKey pasted) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _opening = true;
      _error = null;
    });
    final String privateKey;
    try {
      privateKey = await openPastedKey(pasted, _password.text);
    } on Nip49WrongPasswordException {
      return _fail(l10n.wrongPassword);
    } on Object {
      return _fail(l10n.keyInvalid);
    }
    if (!mounted) return;
    setState(() => _opening = false);
    final navigator = Navigator.of(context);
    if (privateKey != widget.identity.privateKey) {
      if (await _confirmReplace() != true) return;
      await widget.identity.replace(privateKey);
      widget.settings
        ..backedUp = true
        ..backupOffered = true;
    }
    navigator.popUntil((route) => route.isFirst);
  }

  void _fail(String error) {
    if (!mounted) return;
    setState(() {
      _opening = false;
      _error = error;
    });
  }

  Future<bool?> _confirmReplace() {
    final l10n = AppLocalizations.of(context);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.replaceKeyTitle),
        content: Text(
          widget.settings.backedUp
              ? l10n.replaceKeyBody
              : l10n.replaceKeyUnsaved,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.replace),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pasted = _pasted;
    final ready =
        !_opening &&
        switch (pasted) {
          PlainKey() => true,
          EncryptedKey() => _password.text.isNotEmpty,
          null => false,
        };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.restoreKey)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l10n.restoreIntro),
          const SizedBox(height: 20),
          TextField(
            controller: _key,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: l10n.keyField,
              errorText: _key.text.trim().isNotEmpty && pasted == null
                  ? l10n.keyInvalid
                  : null,
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          if (pasted is EncryptedKey) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: l10n.password),
              onChanged: (_) => setState(() => _error = null),
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: ready && pasted != null ? () => _restore(pasted) : null,
            child: _opening
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.restore),
          ),
        ],
      ),
    );
  }
}
