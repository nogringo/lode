import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _privateKeyKey = 'lode_private_key';

/// The keypair made at first launch, so the feed can learn from someone who
/// never signed up.
Future<Bip340Signer> loadOrCreateIdentity([
  FlutterSecureStorage storage = const FlutterSecureStorage(),
]) async {
  final saved = await storage.read(key: _privateKeyKey);
  if (saved != null) return Bip340Signer(saved);
  final privateKey = Bip340.generateKeyPair().privateKey;
  await storage.write(key: _privateKeyKey, value: privateKey);
  return Bip340Signer(privateKey);
}
