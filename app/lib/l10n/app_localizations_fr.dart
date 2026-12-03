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
  String get nostrUnreachable => 'Impossible de joindre Nostr. Réessaie.';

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

  @override
  String get yourKey => 'Ta clé Nostr';

  @override
  String get backUpKey => 'Sauvegarder ma clé';

  @override
  String get keyBackedUp => 'Sauvegardée';

  @override
  String get keyNotBackedUp => 'Pas encore sauvegardée';

  @override
  String get restoreKey => 'Restaurer une clé';

  @override
  String get restoreKeyHint => 'Depuis une nsec ou une ncryptsec';

  @override
  String get backupIntro =>
      'Cette clé est ton compte Nostr : Lode l\'a créée pour toi et signe tes likes avec. Sans copie, le compte part avec ce téléphone.';

  @override
  String get backupPasswordIntro =>
      'Protège-la par un mot de passe, puis garde le résultat dans un gestionnaire de mots de passe. Il te faudra les deux pour la restaurer.';

  @override
  String get password => 'Mot de passe';

  @override
  String get confirmPassword => 'Confirme le mot de passe';

  @override
  String get passwordsDiffer => 'Les mots de passe ne correspondent pas.';

  @override
  String get lockKey => 'Protéger ma clé';

  @override
  String get lockedKey => 'Ta clé protégée (ncryptsec)';

  @override
  String get plainKeyTitle => 'Sans mot de passe (nsec)';

  @override
  String get plainKeyWarning =>
      'Quiconque la voit peut publier à ta place. Ne la copie que dans un endroit sûr.';

  @override
  String get showKey => 'Afficher la clé';

  @override
  String get restoreIntro =>
      'Colle une clé sauvegardée, une nsec ou une ncryptsec. Elle remplace la clé de ce téléphone.';

  @override
  String get keyField => 'Clé';

  @override
  String get keyInvalid => 'Ce n\'est ni une nsec ni une ncryptsec.';

  @override
  String get wrongPassword => 'Mot de passe incorrect.';

  @override
  String get restore => 'Restaurer';

  @override
  String get replaceKeyTitle => 'Remplacer la clé de ce téléphone ?';

  @override
  String get replaceKeyBody =>
      'Lode utilisera la clé restaurée à partir de maintenant, et ton fil repart de zéro.';

  @override
  String get replaceKeyUnsaved =>
      'La clé actuelle n\'est pas sauvegardée : son compte sera perdu.';

  @override
  String get cancel => 'Annuler';

  @override
  String get replace => 'Remplacer';

  @override
  String get backupSuggestionTitle => 'Garde ton compte';

  @override
  String get backupSuggestionBody =>
      'Lode t\'a créé un compte Nostr pour publier tes likes. Sauvegarde sa clé pour le retrouver sur un autre téléphone.';

  @override
  String get later => 'Plus tard';

  @override
  String get backUp => 'Sauvegarder';

  @override
  String get mute => 'Couper le son';

  @override
  String get unmute => 'Activer le son';

  @override
  String get videoPosition => 'Position dans la vidéo';

  @override
  String get share => 'Partager';

  @override
  String get moreActions => 'Plus d\'options';

  @override
  String get notInterested => 'Pas intéressé';

  @override
  String get report => 'Signaler';

  @override
  String block(String name) {
    return 'Bloquer $name';
  }

  @override
  String unblock(String name) {
    return 'Débloquer $name';
  }

  @override
  String get reportTitle => 'Pourquoi signaler cette note ?';

  @override
  String get reportSpam => 'Spam ou arnaque';

  @override
  String get reportNudity => 'Nudité ou contenu sexuel';

  @override
  String get reportProfanity => 'Haine ou insultes';

  @override
  String get reportIllegal => 'Contenu illégal';

  @override
  String get reportImpersonation => 'Usurpation d\'identité';

  @override
  String get reportMalware => 'Logiciel malveillant';

  @override
  String get reportOther => 'Autre chose';

  @override
  String get dismissedNote => 'Tu ne reverras plus cette note.';

  @override
  String get reportedNote => 'Merci, cette note est signalée et masquée.';

  @override
  String blockedAuthor(String name) {
    return 'Tu ne verras plus $name.';
  }

  @override
  String get undo => 'Annuler';

  @override
  String get follow => 'Suivre';

  @override
  String get following => 'Abonné';

  @override
  String get blockedAuthors => 'Auteurs bloqués';

  @override
  String get blockedAuthorsHint => 'Leurs notes ne s\'affichent jamais';

  @override
  String get noBlockedAuthors => 'Tu n\'as bloqué personne.';

  @override
  String get unblockShort => 'Débloquer';

  @override
  String get blockShort => 'Bloquer';

  @override
  String get keyUnreadableTitle => 'Lode n\'arrive pas à lire ta clé';

  @override
  String get keyUnreadableBody =>
      'Ce téléphone garde ta clé, mais elle ne s\'ouvre pas pour l\'instant. Réessaie. Si ça ne marche jamais, tu peux repartir avec une nouvelle clé.';

  @override
  String get keyUnreadableAgain =>
      'Ça n\'a pas marché. Réessaie dans un instant.';

  @override
  String get startOver => 'Repartir avec une nouvelle clé';

  @override
  String get startOverTitle => 'Repartir avec une nouvelle clé ?';

  @override
  String get startOverBody =>
      'La clé actuelle sera effacée de ce téléphone. Si tu l\'as sauvegardée, tu pourras la restaurer ensuite depuis les réglages.';

  @override
  String get startOverConfirm => 'Repartir de zéro';
}
