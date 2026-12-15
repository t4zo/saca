import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/config/environment.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/data/repositories/auth_repository.dart';
import 'package:saca/data/repositories/category_repository.dart';
import 'package:saca/data/repositories/image_repository.dart';
import 'package:saca/services/board_cache.dart';
import 'package:saca/services/caregiver_pin_storage.dart';
import 'package:saca/services/image_cache_service.dart';
import 'package:saca/services/session_storage.dart';
import 'package:saca/services/settings_storage.dart';
import 'package:saca/services/tts_service.dart';
import 'package:saca/state/auth_notifier.dart';
import 'package:saca/state/settings_notifier.dart';

export 'package:saca/state/auth_notifier.dart' show authProvider;
export 'package:saca/state/board_notifier.dart' show boardProvider;
export 'package:saca/state/board_ui_state.dart' show editModeProvider, phraseProvider, selectedCategoryProvider;
export 'package:saca/state/caregiver_notifier.dart' show caregiverPinProvider, caregiverUnlockedProvider;
export 'package:saca/state/settings_notifier.dart' show settingsProvider;

final apiBaseUrlProvider = Provider<String>((ref) => Environment.apiUrl);

/// O único cliente HTTP do app. O token vem da sessão atual, e um 401 numa
/// requisição autenticada encerra a sessão.
final dioProvider = Provider<Dio>((ref) {
  final dio = createApiClient(
    baseUrl: ref.watch(apiBaseUrlProvider),
    authInterceptor: AuthInterceptor(readToken: () => ref.read(authProvider).value?.token, onUnauthorized: () => ref.read(authProvider.notifier).signOut()),
  );
  ref.onDispose(dio.close);
  return dio;
});

final authRepositoryProvider = Provider((ref) => AuthRepository(ref.watch(dioProvider)));
final categoryRepositoryProvider = Provider((ref) => CategoryRepository(ref.watch(dioProvider)));
final imageRepositoryProvider = Provider((ref) => ImageRepository(ref.watch(dioProvider)));

final sessionStorageProvider = Provider((ref) => SessionStorage());
final caregiverPinStorageProvider = Provider((ref) => CaregiverPinStorage());
final boardCacheProvider = Provider((ref) => BoardCache());
final imageCacheServiceProvider = Provider((ref) => ImageCacheService());

/// Carregado antes do `runApp` (veja `main.dart`) e passado por override.
final settingsStorageProvider = Provider<SettingsStorage>((ref) => throw UnimplementedError('settingsStorageProvider precisa de override'));

/// A fala segue a velocidade, o tom e a voz dos Ajustes.
final ttsServiceProvider = Provider((ref) {
  final tts = TtsService();
  tts.applySettings(ref.read(settingsProvider));
  ref.listen(settingsProvider, (previous, next) => tts.applySettings(next));
  return tts;
});
