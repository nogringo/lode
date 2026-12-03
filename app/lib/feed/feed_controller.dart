import 'package:dostr_nip01/dostr_nip01.dart';

import '../api/lode_api.dart';
import '../config.dart';
import '../controller.dart';
import '../nostr/profile.dart';
import '../settings.dart';
import 'moderation.dart';
import 'note_content.dart';
import 'view_tracker.dart';

class FeedItem {
  FeedItem(this.event, this.profile, {this.mentioned = const {}})
    : content = NoteContent.of(event, mentioned: mentioned);

  final Nip01Event event;
  final Profile? profile;

  /// Profiles of the people [event] may mention, by pubkey.
  final Map<String, Profile> mentioned;
  final NoteContent content;

  /// This item, with the profiles it lacked taken from [found].
  FeedItem withProfiles(Map<String, Profile> found) => FeedItem(
    event,
    profile ?? found[event.pubkey],
    mentioned: {...mentioned, ...found},
  );
}

class FeedController extends Controller {
  FeedController({
    required this.api,
    required this.languages,
    required this.settings,
    required this.moderation,
    required this.metadataOf,
    ViewTracker? tracker,
  }) {
    this.tracker = tracker ?? ViewTracker(send: api.sendViews);
    moderation.addListener(_onModeration);
  }

  final LodeApi api;
  final List<String> languages;
  final Settings settings;
  final Moderation moderation;

  /// Where the profiles the server lacks are read, from relays.
  final Future<Nip01Event?> Function(String pubkey) metadataOf;
  late final ViewTracker tracker;

  final items = <FeedItem>[];
  final _ids = <String>{};
  int _page = 0;
  bool loading = false;
  Object? error;

  /// Whether the server had nothing more to show on its last answer.
  bool exhausted = false;

  Future<void> loadMore() async {
    if (loading) return;
    loading = true;
    error = null;
    update();
    try {
      final page = await api.feed(
        limit: feedPageSize,
        languages: languages,
        sensitive: settings.sensitive,
      );
      final added = [
        for (final event in page.events)
          if (_ids.add(event.id) && moderation.hidden(event) == null)
            FeedItem(
              event,
              page.profiles[event.pubkey],
              mentioned: page.profiles,
            ),
      ];
      items.addAll(added);
      _fillProfiles(added).ignore();
      exhausted = page.events.isEmpty;
      // The page view reports page changes only: not the page it opens on, nor
      // a loading page that turns into a note under the viewer's eyes.
      if (_visibleAt(_page) case final id? when !tracker.showing) {
        tracker.show(id);
      }
    } catch (e) {
      error = e;
    } finally {
      loading = false;
      update();
    }
  }

  /// Asks relays for the authors and mentioned people of [added] whom the
  /// server had no profile of, and shows them once found.
  Future<void> _fillProfiles(List<FeedItem> added) async {
    final found = await profilesOf({
      for (final item in added) ...[
        if (item.profile == null) item.event.pubkey,
        for (final pubkey in mentionedPubkeys(item.event))
          if (!item.mentioned.containsKey(pubkey)) pubkey,
      ],
    }, metadataOf);
    if (found.isEmpty) return;
    for (final item in added) {
      final index = items.indexOf(item);
      if (index >= 0) items[index] = item.withProfiles(found);
    }
    update();
  }

  void onPageShown(int index) {
    _page = index;
    tracker.show(_visibleAt(index));
    _loadIfNearEnd();
  }

  /// The viewer is not interested in [item]: it hides, and its view tells
  /// the server.
  void dismiss(FeedItem item) {
    tracker.dismiss(item.event.id);
    moderation.dismiss(item.event);
  }

  void onShared(FeedItem item) => tracker.markShared(item.event.id);

  void onProfileOpened(FeedItem item) =>
      tracker.markProfileOpened(item.event.id);

  void onVideoPlayed(FeedItem item, Duration step, Duration length) =>
      tracker.addPlayed(item.event.id, step, length);

  void _loadIfNearEnd() {
    if (_page >= items.length - feedPrefetchDistance && !exhausted) loadMore();
  }

  String? _visibleAt(int index) =>
      index >= 0 &&
          index < items.length &&
          moderation.hidden(items[index].event) == null
      ? items[index].event.id
      : null;

  /// Hidden notes leave the pages ahead. The one on screen and those behind
  /// it stay in place, so the viewer does not jump to another note.
  void _onModeration() {
    final before = items.length;
    for (var i = items.length - 1; i > _page; i--) {
      if (moderation.hidden(items[i].event) != null) items.removeAt(i);
    }
    final visible = _visibleAt(_page);
    if (tracker.current != visible) tracker.show(visible);
    if (items.length != before) {
      update();
      _loadIfNearEnd();
    }
  }

  Future<void> onHidden() async {
    tracker.pause();
    await tracker.flush();
  }

  void onShown() => tracker.resume();

  @override
  void dispose() {
    moderation.removeListener(_onModeration);
    super.dispose();
  }
}
