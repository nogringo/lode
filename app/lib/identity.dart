import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'controller.dart';

const _privateKeyKey = 'lode_private_key';

/// Where the key lives. By default the plugin erases what it fails to read,
/// which would turn a passing Keystore error into a lost account.
const keyStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(resetOnError: false),
);

/// The viewer's key: made at first launch, so the feed can learn from someone
/// who never signed up, and replaced when they restore another one.
class Identity extends Controller {
  Identity(this._signer, {this._storage = keyStorage});

  /// Throws when the phone holds a key it cannot read: a new one would replace
  /// it for good, which only [startOver] does, once the viewer agrees.
  static Future<Identity> load([
    FlutterSecureStorage storage = keyStorage,
  ]) async {
    final saved = await storage.read(key: _privateKeyKey);
    if (saved != null) return Identity(Bip340Signer(saved), storage: storage);
    return _create(storage);
  }

  /// A new key in place of one the phone cannot read. [eraser] clears what
  /// it cannot decrypt, which [storage] refuses to do.
  static Future<Identity> startOver({
    FlutterSecureStorage storage = keyStorage,
    FlutterSecureStorage eraser = const FlutterSecureStorage(),
  }) async {
    await eraser.delete(key: _privateKeyKey);
    return _create(storage);
  }

  static Future<Identity> _create(FlutterSecureStorage storage) async {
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
