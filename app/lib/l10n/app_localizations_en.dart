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
  String get nostrUnreachable => 'Couldn\'t reach Nostr. Try again.';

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

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get videoPosition => 'Video position';

  @override
  String get share => 'Share';

  @override
  String get moreActions => 'More';

  @override
  String get notInterested => 'Not interested';

  @override
  String get report => 'Report';

  @override
  String block(String name) {
    return 'Block $name';
  }

  @override
  String unblock(String name) {
    return 'Unblock $name';
  }

  @override
  String get reportTitle => 'Why report this note?';

  @override
  String get reportSpam => 'Spam or scam';

  @override
  String get reportNudity => 'Nudity or sexual content';

  @override
  String get reportProfanity => 'Hate or insults';

  @override
  String get reportIllegal => 'Illegal content';

  @override
  String get reportImpersonation => 'Impersonation';

  @override
  String get reportMalware => 'Malware';

  @override
  String get reportOther => 'Something else';

  @override
  String get dismissedNote => 'You won\'t see this note again.';

  @override
  String get reportedNote => 'Thanks. This note is reported and hidden.';

  @override
  String blockedAuthor(String name) {
    return 'You won\'t see $name anymore.';
  }

  @override
  String get undo => 'Undo';

  @override
  String get follow => 'Follow';

  @override
  String get following => 'Following';

  @override
  String get blockedAuthors => 'Blocked authors';

  @override
  String get blockedAuthorsHint => 'Their notes never show';

  @override
  String get noBlockedAuthors => 'You haven\'t blocked anyone.';

  @override
  String get unblockShort => 'Unblock';

  @override
  String get blockShort => 'Block';

  @override
  String get keyUnreadableTitle => 'Lode can\'t read your key';

  @override
  String get keyUnreadableBody =>
      'This phone keeps your key, but it won\'t open right now. Try again. If it never works, you can start over with a new key.';

  @override
  String get keyUnreadableAgain => 'It didn\'t work. Try again in a moment.';

  @override
  String get startOver => 'Start over with a new key';

  @override
  String get startOverTitle => 'Start over with a new key?';

  @override
  String get startOverBody =>
      'The current key will be erased from this phone. If you backed it up, you can restore it from the settings afterwards.';

  @override
  String get startOverConfirm => 'Start over';
}
