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

  @override
  String get yourKey => 'Your Nostr key';

  @override
  String get backUpKey => 'Back up my key';

  @override
  String get keyBackedUp => 'Backed up';

  @override
  String get keyNotBackedUp => 'Not backed up yet';

  @override
  String get restoreKey => 'Restore a key';

  @override
  String get restoreKeyHint => 'From an nsec or an ncryptsec';

  @override
  String get backupIntro =>
      'This key is your Nostr account: Lode made it for you and signs your likes with it. Without a copy, the account goes with this phone.';

  @override
  String get backupPasswordIntro =>
      'Lock it with a password, then keep the result in a password manager. You will need both to restore it.';

  @override
  String get password => 'Password';

  @override
  String get confirmPassword => 'Confirm the password';

  @override
  String get passwordsDiffer => 'The passwords differ.';

  @override
  String get lockKey => 'Lock my key';

  @override
  String get lockedKey => 'Your locked key (ncryptsec)';

  @override
  String get plainKeyTitle => 'Without a password (nsec)';

  @override
  String get plainKeyWarning =>
      'Anyone who sees it can post as you. Only copy it into a place you trust.';

  @override
  String get showKey => 'Show the key';

  @override
  String get restoreIntro =>
      'Paste a key you saved, an nsec or an ncryptsec. It replaces this phone\'s key.';

  @override
  String get keyField => 'Key';

  @override
  String get keyInvalid => 'This is neither an nsec nor an ncryptsec.';

  @override
  String get wrongPassword => 'Wrong password.';

  @override
  String get restore => 'Restore';

  @override
  String get replaceKeyTitle => 'Replace this phone\'s key?';

  @override
  String get replaceKeyBody =>
      'Lode will use the restored key from now on, and your feed starts over.';

  @override
  String get replaceKeyUnsaved =>
      'The current key is not backed up: its account will be lost.';

  @override
  String get cancel => 'Cancel';

  @override
  String get replace => 'Replace';

  @override
  String get backupSuggestionTitle => 'Keep your account';

  @override
  String get backupSuggestionBody =>
      'Lode made you a Nostr account to publish your likes. Back up its key to find it again on another phone.';

  @override
  String get later => 'Later';

  @override
  String get backUp => 'Back up';
}
