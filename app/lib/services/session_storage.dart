import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda a sessão (usuário + token) no armazenamento seguro do sistema
/// (Keychain no iOS, Keystore no Android).
///
/// Versões antigas do app guardavam a sessão em texto puro no
/// SharedPreferences; na primeira leitura ela é migrada e apagada de lá.
class SessionStorage {
  static const _key = '@session';

  final FlutterSecureStorage _secureStorage;

  SessionStorage([FlutterSecureStorage? secureStorage]) : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  Future<String?> readAsync() async {
    final value = await _secureStorage.read(key: _key);
    if (value != null) return value;

    final preferences = await SharedPreferences.getInstance();
    final legacyValue = preferences.getString(_key);
    if (legacyValue == null) return null;

    await _secureStorage.write(key: _key, value: legacyValue);
    await preferences.remove(_key);
    return legacyValue;
  }

  Future<void> writeAsync(String value) => _secureStorage.write(key: _key, value: value);

  Future<void> deleteAsync() async {
    await _secureStorage.delete(key: _key);

    // Remove só a chave da sessão, nunca as demais preferências do app.
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_key);
  }
}
