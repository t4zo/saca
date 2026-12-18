import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/data/models/app_settings.dart';
import 'package:saca/providers.dart';

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  /// Também leva a velocidade, o tom e a voz para o motor de fala.
  @override
  AppSettings build() {
    final settings = ref.read(settingsStorageProvider).read();
    ref.read(ttsServiceProvider).applySettings(settings);
    return settings;
  }

  Future<void> update(AppSettings settings) async {
    state = settings;
    ref.read(ttsServiceProvider).applySettings(settings);
    await ref.read(settingsStorageProvider).writeAsync(settings);
  }
}
