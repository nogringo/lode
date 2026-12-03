// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// No description provided for @feedError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the feed.'**
  String get feedError;

  /// No description provided for @feedWarmingUp.
  ///
  /// In en, this message translates to:
  /// **'The feed is warming up. Try again in a minute.'**
  String get feedWarmingUp;

  /// No description provided for @feedEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing new for now.'**
  String get feedEmpty;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @readMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get readMore;

  /// No description provided for @minutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String minutesAgo(int count);

  /// No description provided for @hoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} h'**
  String hoursAgo(int count);

  /// No description provided for @daysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} d'**
  String daysAgo(int count);

  /// No description provided for @like.
  ///
  /// In en, this message translates to:
  /// **'Like'**
  String get like;

  /// No description provided for @nostrUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach Nostr. Try again.'**
  String get nostrUnreachable;

  /// No description provided for @watchOnYouTube.
  ///
  /// In en, this message translates to:
  /// **'Watch on YouTube'**
  String get watchOnYouTube;

  /// No description provided for @openFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the video.'**
  String get openFailed;

  /// No description provided for @linkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link.'**
  String get linkOpenFailed;

  /// No description provided for @monthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} mo'**
  String monthsAgo(int count);

  /// No description provided for @yearsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} y'**
  String yearsAgo(int count);

  /// No description provided for @readArticle.
  ///
  /// In en, this message translates to:
  /// **'Read the article'**
  String get readArticle;

  /// No description provided for @authorHasNoNotes.
  ///
  /// In en, this message translates to:
  /// **'No notes found on this author\'s relays.'**
  String get authorHasNoNotes;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @sensitiveContent.
  ///
  /// In en, this message translates to:
  /// **'Sensitive content'**
  String get sensitiveContent;

  /// No description provided for @sensitiveContentHint.
  ///
  /// In en, this message translates to:
  /// **'Show what authors mark as sensitive, such as nudity.'**
  String get sensitiveContentHint;

  /// No description provided for @yourKey.
  ///
  /// In en, this message translates to:
  /// **'Your Nostr key'**
  String get yourKey;

  /// No description provided for @backUpKey.
  ///
  /// In en, this message translates to:
  /// **'Back up my key'**
  String get backUpKey;

  /// No description provided for @keyBackedUp.
  ///
  /// In en, this message translates to:
  /// **'Backed up'**
  String get keyBackedUp;

  /// No description provided for @keyNotBackedUp.
  ///
  /// In en, this message translates to:
  /// **'Not backed up yet'**
  String get keyNotBackedUp;

  /// No description provided for @restoreKey.
  ///
  /// In en, this message translates to:
  /// **'Restore a key'**
  String get restoreKey;

  /// No description provided for @restoreKeyHint.
  ///
  /// In en, this message translates to:
  /// **'From an nsec or an ncryptsec'**
  String get restoreKeyHint;

  /// No description provided for @backupIntro.
  ///
  /// In en, this message translates to:
  /// **'This key is your Nostr account: Lode made it for you and signs your likes with it. Without a copy, the account goes with this phone.'**
  String get backupIntro;

  /// No description provided for @backupPasswordIntro.
  ///
  /// In en, this message translates to:
  /// **'Lock it with a password, then keep the result in a password manager. You will need both to restore it.'**
  String get backupPasswordIntro;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm the password'**
  String get confirmPassword;

  /// No description provided for @passwordsDiffer.
  ///
  /// In en, this message translates to:
  /// **'The passwords differ.'**
  String get passwordsDiffer;

  /// No description provided for @lockKey.
  ///
  /// In en, this message translates to:
  /// **'Lock my key'**
  String get lockKey;

  /// No description provided for @lockedKey.
  ///
  /// In en, this message translates to:
  /// **'Your locked key (ncryptsec)'**
  String get lockedKey;

  /// No description provided for @plainKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Without a password (nsec)'**
  String get plainKeyTitle;

  /// No description provided for @plainKeyWarning.
  ///
  /// In en, this message translates to:
  /// **'Anyone who sees it can post as you. Only copy it into a place you trust.'**
  String get plainKeyWarning;

  /// No description provided for @showKey.
  ///
  /// In en, this message translates to:
  /// **'Show the key'**
  String get showKey;

  /// No description provided for @restoreIntro.
  ///
  /// In en, this message translates to:
  /// **'Paste a key you saved, an nsec or an ncryptsec. It replaces this phone\'s key.'**
  String get restoreIntro;

  /// No description provided for @keyField.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get keyField;

  /// No description provided for @keyInvalid.
  ///
  /// In en, this message translates to:
  /// **'This is neither an nsec nor an ncryptsec.'**
  String get keyInvalid;

  /// No description provided for @wrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password.'**
  String get wrongPassword;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @replaceKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace this phone\'s key?'**
  String get replaceKeyTitle;

  /// No description provided for @replaceKeyBody.
  ///
  /// In en, this message translates to:
  /// **'Lode will use the restored key from now on, and your feed starts over.'**
  String get replaceKeyBody;

  /// No description provided for @replaceKeyUnsaved.
  ///
  /// In en, this message translates to:
  /// **'The current key is not backed up: its account will be lost.'**
  String get replaceKeyUnsaved;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @backupSuggestionTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep your account'**
  String get backupSuggestionTitle;

  /// No description provided for @backupSuggestionBody.
  ///
  /// In en, this message translates to:
  /// **'Lode made you a Nostr account to publish your likes. Back up its key to find it again on another phone.'**
  String get backupSuggestionBody;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @backUp.
  ///
  /// In en, this message translates to:
  /// **'Back up'**
  String get backUp;

  /// No description provided for @mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// No description provided for @videoPosition.
  ///
  /// In en, this message translates to:
  /// **'Video position'**
  String get videoPosition;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreActions;

  /// No description provided for @notInterested.
  ///
  /// In en, this message translates to:
  /// **'Not interested'**
  String get notInterested;

  /// No description provided for @report.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get report;

  /// No description provided for @block.
  ///
  /// In en, this message translates to:
  /// **'Block {name}'**
  String block(String name);

  /// No description provided for @unblock.
  ///
  /// In en, this message translates to:
  /// **'Unblock {name}'**
  String unblock(String name);

  /// No description provided for @reportTitle.
  ///
  /// In en, this message translates to:
  /// **'Why report this note?'**
  String get reportTitle;

  /// No description provided for @reportSpam.
  ///
  /// In en, this message translates to:
  /// **'Spam or scam'**
  String get reportSpam;

  /// No description provided for @reportNudity.
  ///
  /// In en, this message translates to:
  /// **'Nudity or sexual content'**
  String get reportNudity;

  /// No description provided for @reportProfanity.
  ///
  /// In en, this message translates to:
  /// **'Hate or insults'**
  String get reportProfanity;

  /// No description provided for @reportIllegal.
  ///
  /// In en, this message translates to:
  /// **'Illegal content'**
  String get reportIllegal;

  /// No description provided for @reportImpersonation.
  ///
  /// In en, this message translates to:
  /// **'Impersonation'**
  String get reportImpersonation;

  /// No description provided for @reportMalware.
  ///
  /// In en, this message translates to:
  /// **'Malware'**
  String get reportMalware;

  /// No description provided for @reportOther.
  ///
  /// In en, this message translates to:
  /// **'Something else'**
  String get reportOther;

  /// No description provided for @dismissedNote.
  ///
  /// In en, this message translates to:
  /// **'You won\'t see this note again.'**
  String get dismissedNote;

  /// No description provided for @reportedNote.
  ///
  /// In en, this message translates to:
  /// **'Thanks. This note is reported and hidden.'**
  String get reportedNote;

  /// No description provided for @blockedAuthor.
  ///
  /// In en, this message translates to:
  /// **'You won\'t see {name} anymore.'**
  String blockedAuthor(String name);

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @follow.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get follow;

  /// No description provided for @following.
  ///
  /// In en, this message translates to:
  /// **'Following'**
  String get following;

  /// No description provided for @blockedAuthors.
  ///
  /// In en, this message translates to:
  /// **'Blocked authors'**
  String get blockedAuthors;

  /// No description provided for @blockedAuthorsHint.
  ///
  /// In en, this message translates to:
  /// **'Their notes never show'**
  String get blockedAuthorsHint;

  /// No description provided for @noBlockedAuthors.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t blocked anyone.'**
  String get noBlockedAuthors;

  /// No description provided for @unblockShort.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get unblockShort;

  /// No description provided for @blockShort.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get blockShort;

  /// No description provided for @keyUnreadableTitle.
  ///
  /// In en, this message translates to:
  /// **'Lode can\'t read your key'**
  String get keyUnreadableTitle;

  /// No description provided for @keyUnreadableBody.
  ///
  /// In en, this message translates to:
  /// **'This phone keeps your key, but it won\'t open right now. Try again. If it never works, you can start over with a new key.'**
  String get keyUnreadableBody;

  /// No description provided for @keyUnreadableAgain.
  ///
  /// In en, this message translates to:
  /// **'It didn\'t work. Try again in a moment.'**
  String get keyUnreadableAgain;

  /// No description provided for @startOver.
  ///
  /// In en, this message translates to:
  /// **'Start over with a new key'**
  String get startOver;

  /// No description provided for @startOverTitle.
  ///
  /// In en, this message translates to:
  /// **'Start over with a new key?'**
  String get startOverTitle;

  /// No description provided for @startOverBody.
  ///
  /// In en, this message translates to:
  /// **'The current key will be erased from this phone. If you backed it up, you can restore it from the settings afterwards.'**
  String get startOverBody;

  /// No description provided for @startOverConfirm.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get startOverConfirm;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
