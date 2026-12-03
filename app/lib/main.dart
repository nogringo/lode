import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'account/people_list.dart';
import 'account/unreadable_key_screen.dart';
import 'api/lode_api.dart';
import 'config.dart';
import 'feed/disk_image.dart';
import 'feed/feed_controller.dart';
import 'feed/feed_screen.dart';
import 'feed/likes.dart';
import 'feed/moderation.dart';
import 'feed/note_pager.dart';
import 'feed/view_tracker.dart';
import 'hot_restart.dart';
import 'identity.dart';
import 'l10n/app_localizations.dart';
import 'nostr/nostr_client.dart';
import 'settings.dart';
import 'storage.dart';
import 'viewer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  quitPlayersLeftByHotRestart();
  MediaKit.ensureInitialized();
  final support = (await getApplicationSupportDirectory()).path;
  final settings = await Settings.load(
    JsonFile(File('$support/settings.json')),
  );
  ImageDiskCache.shared.prune().ignore();

  /// False when the key could not be read or made.
  Future<bool> open(Future<Identity> Function() identity) async {
    final Identity opened;
    try {
      opened = await identity();
    } on Object catch (error) {
      debugPrint('lode: no key: $error');
      return false;
    }
    runApp(
      LodeApp(
        identity: opened,
        settings: settings,
        nostr: NostrClient(),
        likesFile: JsonFile(File('$support/likes.json')),
        viewsFile: JsonFile(File('$support/views.json')),
        languages: [
          for (final locale in PlatformDispatcher.instance.locales)
            locale.toLanguageTag(),
        ],
      ),
    );
    return true;
  }

  if (!await open(Identity.load)) {
    runApp(
      LodeMaterialApp(
        home: UnreadableKeyScreen(
          retry: () => open(Identity.load),
          startOver: () => open(Identity.startOver),
        ),
      ),
    );
  }
}

class LodeApp extends StatefulWidget {
  const LodeApp({
    super.key,
    required this.identity,
    required this.settings,
    required this.nostr,
    required this.likesFile,
    required this.viewsFile,
    required this.languages,
  });

  final Identity identity;
  final Settings settings;
  final NostrClient nostr;
  final JsonFile likesFile;
  final JsonFile viewsFile;
  final List<String> languages;

  @override
  State<LodeApp> createState() => _LodeAppState();
}

class _LodeAppState extends State<LodeApp> {
  late _Session _session = _open();

  @override
  void initState() {
    super.initState();
    widget.identity.addListener(_onKeyReplaced);
  }

  @override
  void dispose() {
    widget.identity.removeListener(_onKeyReplaced);
    _session.close();
    super.dispose();
  }

  _Session _open() {
    final signer = widget.identity.signer;
    final nostr = widget.nostr;
    PeopleList list(int kind) => PeopleList(
      kind: kind,
      signer: signer,
      lookUp: nostr.listOf,
      send: nostr.send,
    )..load().ignore();
    final viewer = Viewer(
      settings: widget.settings,
      likes: Likes(signer: signer, send: nostr.send, file: widget.likesFile)
        ..load().ignore(),
      follows: list(followListKind),
      moderation: Moderation(
        blocked: list(muteListKind),
        signer: signer,
        send: nostr.send,
      ),
    );
    final api = LodeApi(server: Uri.parse(lodeServer), signer: signer);
    return _Session(
      feed: FeedController(
        api: api,
        tracker: ViewTracker(
          send: api.sendViews,
          file: widget.viewsFile,
          pubkey: signer.publicKey,
        )..load().ignore(),
        languages: widget.languages,
        settings: widget.settings,
        moderation: viewer.moderation,
        metadataOf: nostr.metadataOf,
      ),
      viewer: viewer,
    );
  }

  // Everything the old key signed for goes with it, and the feed starts over.
  void _onKeyReplaced() {
    final previous = _session;
    setState(() => _session = _open());
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.close());
  }

  @override
  Widget build(BuildContext context) {
    return LodeMaterialApp(
      home: FeedScreen(
        key: ValueKey(widget.identity.signer.publicKey),
        controller: _session.feed,
        viewer: _session.viewer,
        identity: widget.identity,
        authors: widget.nostr,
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

class _Session {
  _Session({required this.feed, required this.viewer});

  final FeedController feed;
  final Viewer viewer;

  /// Sends the views still pending, under the key that saw them.
  void close() {
    feed.onHidden().whenComplete(() {
      feed.dispose();
      viewer.dispose();
    }).ignore();
  }
}
