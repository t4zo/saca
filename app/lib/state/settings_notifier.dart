import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/data/models/app_settings.dart';
import 'package:saca/providers.dart';

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(settingsStorageProvider).read();

  Future<void> update(AppSettings settings) async {
    state = settings;
    await ref.read(settingsStorageProvider).writeAsync(settings);
  }
}
