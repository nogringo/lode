import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
          ],
        ),
      ),
    );
  }
}
