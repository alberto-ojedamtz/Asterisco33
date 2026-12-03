import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda la clave del anillo en el almacén cifrado de Android (Keystore).
///
/// La clave es la única forma de hablar con el anillo: el anillo no la devuelve
/// nunca. Si se pierde, solo un nuevo restablecimiento de fábrica lo arregla.
class KeyStore {
  KeyStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _key = 'ring_key_hex';
  static const _serial = 'ring_serial';
  static const _remoteId = 'ring_remote_id';

  Future<String?> keyHex() => _storage.read(key: _key);
  Future<String?> serial() => _storage.read(key: _serial);
  Future<String?> remoteId() => _storage.read(key: _remoteId);

  Future<void> saveKey(String keyHex, String serial) async {
    await _storage.write(key: _key, value: keyHex);
    await _storage.write(key: _serial, value: serial);
  }

  Future<void> saveRemoteId(String id) => _storage.write(key: _remoteId, value: id);

  Future<void> forget() async {
    await _storage.delete(key: _key);
    await _storage.delete(key: _serial);
    await _storage.delete(key: _remoteId);
  }
}
