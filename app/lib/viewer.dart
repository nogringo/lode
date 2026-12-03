import 'account/people_list.dart';
import 'feed/likes.dart';
import 'feed/moderation.dart';
import 'settings.dart';

/// The viewer's settings, and what they do under their key: likes, follows,
/// blocks and reports.
class Viewer {
  Viewer({
    required this.settings,
    required this.likes,
    required this.follows,
    required this.moderation,
  });

  final Settings settings;
  final Likes likes;
  final PeopleList follows;
  final Moderation moderation;

  String get pubkey => likes.signer.publicKey;

  /// Leaves [settings], which outlive the key.
  void dispose() {
    likes.dispose();
    follows.dispose();
    moderation.dispose();
    moderation.blocked.dispose();
  }
}
