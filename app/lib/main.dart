import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'api/lode_api.dart';
import 'config.dart';
import 'feed/disk_image.dart';
import 'feed/feed_controller.dart';
import 'feed/feed_screen.dart';
import 'feed/likes.dart';
import 'feed/note_pager.dart';
import 'hot_restart.dart';
import 'identity.dart';
import 'l10n/app_localizations.dart';
import 'nostr/nostr_client.dart';
import 'settings.dart';
import 'storage.dart';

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
  final support = (await getApplicationSupportDirectory()).path;
  final likes = Likes(
    signer: signer,
    send: nostr.send,
    file: JsonFile(File('$support/likes.json')),
  );
  await likes.load();
  final settings = await Settings.load(
    JsonFile(File('$support/settings.json')),
  );
  ImageDiskCache.shared.prune().ignore();
  runApp(
    LodeApp(
      controller: FeedController(
        api: api,
        languages: languages,
        settings: settings,
      ),
      likes: likes,
      settings: settings,
      nostr: nostr,
    ),
  );
}

class LodeApp extends StatelessWidget {
  const LodeApp({
    super.key,
    required this.controller,
    required this.likes,
    required this.settings,
    required this.nostr,
  });

  final FeedController controller;
  final Likes likes;
  final Settings settings;
  final NostrClient nostr;

  @override
  Widget build(BuildContext context) {
    return LodeMaterialApp(
      home: FeedScreen(
        controller: controller,
        likes: likes,
        settings: settings,
        authors: nostr,
      ),
    );
  }
}

class LodeMaterialApp extends StatelessWidget {
  const LodeMaterialApp({super.key, required this.home});

  final Widget home;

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
      navigatorObservers: [pagerRoutes],
      home: home,
    );
  }
}
