// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get feedError => 'Couldn\'t load the feed.';

  @override
  String get feedWarmingUp => 'The feed is warming up. Try again in a minute.';

  @override
  String get feedEmpty => 'Nothing new for now.';

  @override
  String get retry => 'Retry';

  @override
  String get readMore => 'Read more';

  @override
  String minutesAgo(int count) {
    return '$count min';
  }

  @override
  String hoursAgo(int count) {
    return '$count h';
  }

  @override
  String daysAgo(int count) {
    return '$count d';
  }

  @override
  String get like => 'Like';

  @override
  String get likeFailed => 'Couldn\'t reach Nostr. Try again.';

  @override
  String get watchOnYouTube => 'Watch on YouTube';

  @override
  String get openFailed => 'Couldn\'t open the video.';

  @override
  String get linkOpenFailed => 'Couldn\'t open the link.';

  @override
  String monthsAgo(int count) {
    return '$count mo';
  }

  @override
  String yearsAgo(int count) {
    return '$count y';
  }

  @override
  String get readArticle => 'Read the article';

  @override
  String get authorHasNoNotes => 'No notes found on this author\'s relays.';

  @override
  String get copy => 'Copy';

  @override
  String get settings => 'Settings';

  @override
  String get sensitiveContent => 'Sensitive content';

  @override
  String get sensitiveContentHint =>
      'Show what authors mark as sensitive, such as nudity.';
}
