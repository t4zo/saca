import 'dart:convert';

import 'package:saca/data/models/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda as preferências do app. A leitura é síncrona para a prancha já
/// abrir com o tamanho certo; por isso [load] roda antes do `runApp`.
class SettingsStorage {
  static const _key = '@settings';

  final SharedPreferences? _preferences;

  SettingsStorage(SharedPreferences preferences) : _preferences = preferences;

  /// Sem persistência (testes).
  SettingsStorage.memory() : _preferences = null;

  AppSettings? _memory;

  static Future<SettingsStorage> load() async => SettingsStorage(await SharedPreferences.getInstance());

  AppSettings read() {
    final preferences = _preferences;
    if (preferences == null) return _memory ?? const AppSettings();

    try {
      final stored = preferences.getString(_key);
      return stored == null ? const AppSettings() : AppSettings.fromJson(json.decode(stored) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> writeAsync(AppSettings settings) async {
    final preferences = _preferences;
    if (preferences == null) {
      _memory = settings;
      return;
    }
    await preferences.setString(_key, json.encode(settings.toJson()));
  }
}
