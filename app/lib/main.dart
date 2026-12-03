import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'api/lode_api.dart';
import 'config.dart';
import 'feed/feed_controller.dart';
import 'feed/feed_screen.dart';
import 'feed/likes.dart';
import 'hot_restart.dart';
import 'identity.dart';
import 'l10n/app_localizations.dart';
import 'nostr/nostr_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  quitPlayersLeftByHotRestart();
  MediaKit.ensureInitialized();
  final signer = await loadOrCreateIdentity();
  final api = LodeApi(server: Uri.parse(lodeServer), signer: signer);
  final languages = [
    for (final locale in PlatformDispatcher.instance.locales)
      locale.toLanguageTag(),
  ];
  final nostr = NostrClient();
  runApp(
    LodeApp(
      controller: FeedController(api: api, languages: languages),
      likes: Likes(signer: signer, send: nostr.send),
    ),
  );
}

class LodeApp extends StatelessWidget {
  const LodeApp({super.key, required this.controller, required this.likes});

  final FeedController controller;
  final Likes likes;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lode',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFFE0A526),
      ),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: FeedScreen(controller: controller, likes: likes),
    );
  }
}
