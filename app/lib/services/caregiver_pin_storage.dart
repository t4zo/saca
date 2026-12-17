import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// PIN do cuidador, no armazenamento seguro do sistema.
class CaregiverPinStorage {
  static const _key = '@caregiver_pin';

  final FlutterSecureStorage _secureStorage;

  CaregiverPinStorage([FlutterSecureStorage? secureStorage]) : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  Future<String?> readAsync() => _secureStorage.read(key: _key);

  Future<void> writeAsync(String pin) => _secureStorage.write(key: _key, value: pin);

  Future<void> deleteAsync() => _secureStorage.delete(key: _key);
}
