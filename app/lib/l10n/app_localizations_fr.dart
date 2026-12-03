// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get feedError => 'Impossible de charger le fil.';

  @override
  String get feedWarmingUp => 'Le fil se prépare. Réessaie dans une minute.';

  @override
  String get feedEmpty => 'Rien de nouveau pour l\'instant.';

  @override
  String get retry => 'Réessayer';

  @override
  String get readMore => 'Lire la suite';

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
    return '$count j';
  }

  @override
  String get like => 'J\'aime';

  @override
  String get likeFailed => 'Impossible de joindre Nostr. Réessaie.';

  @override
  String get watchOnYouTube => 'Regarder sur YouTube';

  @override
  String get openFailed => 'Impossible d\'ouvrir la vidéo.';

  @override
  String get linkOpenFailed => 'Impossible d\'ouvrir le lien.';

  @override
  String monthsAgo(int count) {
    return '$count mois';
  }

  @override
  String yearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ans',
      one: '1 an',
    );
    return '$_temp0';
  }

  @override
  String get readArticle => 'Lire l\'article';

  @override
  String get authorHasNoNotes =>
      'Aucune note trouvée sur les relais de cet auteur.';

  @override
  String get copy => 'Copier';

  @override
  String get settings => 'Réglages';

  @override
  String get sensitiveContent => 'Contenu sensible';

  @override
  String get sensitiveContentHint =>
      'Montrer ce que les auteurs marquent comme sensible, comme la nudité.';
}
