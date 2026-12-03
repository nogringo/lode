import 'package:dostr_nip01/dostr_nip01.dart';

import '../controller.dart';
import '../feed/feed_controller.dart';
import '../feed/note_content.dart';
import '../nostr/notes.dart';
import '../nostr/profile.dart';

abstract interface class AuthorSource {
  Future<Nip01Event?> metadataOf(String pubkey);
  Future<List<Nip01Event>> notesOf(String pubkey);
  Future<bool> verifyNip05(String address, String pubkey);
}

/// An author's profile and latest notes, read from their relays rather than
/// ranked by the feed server.
class AuthorController extends Controller {
  AuthorController({
    required this.pubkey,
    required this.source,
    this.profile,
    this.showSensitive = false,
  });

  final String pubkey;
  final AuthorSource source;
  final bool showSensitive;

  /// The feed's copy until the author's relays answer.
  Profile? profile;
  bool nip05Verified = false;
  final notes = <FeedItem>[];
  bool loading = false;

  Future<void> load() async {
    loading = true;
    update();
    final metadata = source.metadataOf(pubkey).then((event) {
      if (event == null) return;
      profile = Profile.tryFromEvent(event) ?? profile;
      update();
    });
    final events = await source.notesOf(pubkey);
    await metadata;
    notes.addAll([
      for (final event in events)
        if (!isReply(event) && (showSensitive || !isMarkedSensitive(event)))
          if (FeedItem(event, profile) case final item
              when item.content.parts.isNotEmpty ||
                  item.content.media.isNotEmpty)
            item,
    ]);
    loading = false;
    update();
    final naming = _nameMentions();
    if (profile?.nip05 case final address?) {
      nip05Verified = await source.verifyNip05(address, pubkey);
      update();
    }
    await naming;
  }

  /// The notes again, with names for the people they mention.
  Future<void> _nameMentions() async {
    final mentioned = await profilesOf({
      for (final item in notes) ...mentionedPubkeys(item.event),
    }, source.metadataOf);
    if (mentioned.isEmpty) return;
    notes.setAll(0, [for (final item in notes) item.withProfiles(mentioned)]);
    update();
  }
}
