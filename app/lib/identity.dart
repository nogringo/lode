import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'controller.dart';

const _privateKeyKey = 'lode_private_key';

/// The viewer's key: made at first launch, so the feed can learn from someone
/// who never signed up, and replaced when they restore another one.
class Identity extends Controller {
  Identity(this._signer, {this._storage = const FlutterSecureStorage()});

  static Future<Identity> load([
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  ]) async {
    final saved = await storage.read(key: _privateKeyKey);
    if (saved != null) return Identity(Bip340Signer(saved), storage: storage);
    final privateKey = Bip340.generateKeyPair().privateKey;
    await storage.write(key: _privateKeyKey, value: privateKey);
    return Identity(Bip340Signer(privateKey), storage: storage);
  }

  final FlutterSecureStorage _storage;
  Bip340Signer _signer;

  Bip340Signer get signer => _signer;

  String get privateKey => _signer.privateKey!;

  Future<void> replace(String privateKey) async {
    final signer = Bip340Signer(privateKey);
    await _storage.write(key: _privateKeyKey, value: privateKey);
    _signer = signer;
    update();
  }
}
