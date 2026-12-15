import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/config/environment.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/data/repositories/auth_repository.dart';
import 'package:saca/data/repositories/category_repository.dart';
import 'package:saca/data/repositories/image_repository.dart';
import 'package:saca/services/session_storage.dart';
import 'package:saca/services/tts_service.dart';
import 'package:saca/state/auth_notifier.dart';

export 'package:saca/state/auth_notifier.dart' show authProvider;
export 'package:saca/state/board_notifier.dart' show boardProvider;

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
final ttsServiceProvider = Provider((ref) => TtsService());
