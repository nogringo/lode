import 'package:dostr_nip01/dostr_nip01.dart';

import '../api/lode_api.dart';
import '../config.dart';
import '../controller.dart';
import '../nostr/profile.dart';
import '../settings.dart';
import 'note_content.dart';
import 'view_tracker.dart';

class FeedItem {
  FeedItem(this.event, this.profile) : content = NoteContent.of(event);

  final Nip01Event event;
  final Profile? profile;
  final NoteContent content;
}

class FeedController extends Controller {
  FeedController({
    required this.api,
    required this.languages,
    required this.settings,
    ViewTracker? tracker,
  }) {
    this.tracker = tracker ?? ViewTracker(send: api.sendViews);
  }

  final LodeApi api;
  final List<String> languages;
  final Settings settings;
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
      for (final event in page.events) {
        if (_ids.add(event.id)) {
          items.add(FeedItem(event, page.profiles[event.pubkey]));
        }
      }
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
