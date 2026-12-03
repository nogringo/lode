import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_nip49/dostr_nip49.dart';

/// A key the viewer pasted to restore it.
sealed class PastedKey {
  const PastedKey();

  /// Null when [input] is neither an nsec nor an ncryptsec (NIP-49).
  static PastedKey? tryParse(String input) {
    final trimmed = input.trim();
    if (Nsec.tryDecode(trimmed) case final nsec?) {
      return PlainKey(nsec.privateKey);
    }
    if (Ncryptsec.tryDecode(trimmed) case final ncryptsec?) {
      return EncryptedKey(ncryptsec);
    }
    return null;
  }
}

final class PlainKey extends PastedKey {
  const PlainKey(this.privateKey);

  final String privateKey;
}

final class EncryptedKey extends PastedKey {
  const EncryptedKey(this.ncryptsec);

  final Ncryptsec ncryptsec;
}

class InvalidKeyException implements Exception {
  const InvalidKeyException();
}

/// The hex private key [pasted] holds, once [password] opens it if needed.
///
/// Throws [Nip49WrongPasswordException] for a wrong password, and
/// [InvalidKeyException] for a key no signer accepts.
Future<String> openPastedKey(PastedKey pasted, String password) async {
  final privateKey = switch (pasted) {
    PlainKey(:final privateKey) => privateKey,
    EncryptedKey(:final ncryptsec) => await ncryptsec.decrypt(password),
  };
  try {
    Bip340.getPublicKey(privateKey);
  } on FormatException {
    throw const InvalidKeyException();
  }
  return privateKey;
}

/// [privateKey] locked with [password], as an ncryptsec.
Future<String> lockKey(
  String privateKey,
  String password, {
  int logN = Ncryptsec.defaultLogN,
}) async =>
    (await Ncryptsec.encrypt(privateKey, password, logN: logN)).encode();
