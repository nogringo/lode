import 'package:dostr_nip01/dostr_nip01.dart';

import '../api/lode_api.dart';
import '../config.dart';
import '../controller.dart';
import '../nostr/profile.dart';
import '../settings.dart';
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
    required this.metadataOf,
    ViewTracker? tracker,
  }) {
    this.tracker = tracker ?? ViewTracker(send: api.sendViews);
  }

  final LodeApi api;
  final List<String> languages;
  final Settings settings;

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
          if (_ids.add(event.id))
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
      if (_page < items.length && !tracker.showing) {
        tracker.show(items[_page].event.id);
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
    tracker.show(index < items.length ? items[index].event.id : null);
    if (index >= items.length - feedPrefetchDistance && !exhausted) loadMore();
  }

  Future<void> onHidden() async {
    tracker.pause();
    await tracker.flush();
  }

  void onShown() => tracker.resume();
}
