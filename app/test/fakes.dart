import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file/memory.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/app_settings.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/data/models/user.dart';
import 'package:saca/data/repositories/auth_repository.dart';
import 'package:saca/data/repositories/category_repository.dart';
import 'package:saca/data/repositories/image_repository.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/board_cache.dart';
import 'package:saca/services/bundled_board.dart';
import 'package:saca/services/caregiver_pin_storage.dart';
import 'package:saca/services/image_cache_service.dart';
import 'package:saca/services/session_storage.dart';
import 'package:saca/services/settings_storage.dart';
import 'package:saca/services/tts_service.dart';

const correctPassword = 'senha 123 ';

class FakeSessionStorage extends SessionStorage {
  String? value;

  /// Demora para apagar, como o armazenamento seguro de alguns aparelhos.
  Duration deleteDelay = Duration.zero;

  @override
  Future<String?> readAsync() async => value;

  @override
  Future<void> writeAsync(String value) async => this.value = value;

  @override
  Future<void> deleteAsync() async {
    if (deleteDelay > Duration.zero) await Future<void>.delayed(deleteDelay);
    value = null;
  }
}

class FakeBoardCache implements BoardCache {
  final Map<int?, List<Category>> saved = {};

  @override
  Future<List<Category>?> readAsync(int? userId) async => saved[userId];

  @override
  Future<void> writeAsync(int? userId, List<Category> categories) async => saved[userId] = categories;

  @override
  Future<void> deleteAsync(int? userId) async => saved.remove(userId);
}

/// `null`: sem prancha embutida, para os testes verem o erro da API.
class FakeBundledBoard extends BundledBoard {
  List<Category>? categories;

  @override
  Future<List<Category>?> readAsync() async => categories;
}

/// Cache de imagens em memória, no lugar do disco e da rede.
class MemoryCacheManager extends Fake implements BaseCacheManager {
  final Map<String, FileInfo> files = {};
  final List<String> downloads = [];
  final Set<String> unavailable = {};

  /// Segura os downloads destas URLs até completar.
  final Map<String, Completer<void>> gates = {};

  /// Como no pacote: pedidos simultâneos da mesma chave usam o mesmo download.
  final Map<String, Future<FileInfo>> _downloading = {};

  @override
  Future<FileInfo?> getFileFromCache(String key, {bool ignoreMemCache = false}) async => files[key];

  @override
  Future<FileInfo> downloadFile(String url, {String? key, Map<String, String>? authHeaders, bool force = false}) =>
      _downloading[key ?? url] ??= _downloadAsync(url, key ?? url).whenComplete(() => unawaited(_downloading.remove(key ?? url)));

  Future<FileInfo> _downloadAsync(String url, String key) async {
    downloads.add(url);
    await gates[url]?.future;
    if (unavailable.contains(url)) throw Exception('sem conexão');
    return files[key] = FileInfo(MemoryFileSystem().file('imagem.png'), FileSource.Online, DateTime(2030), url);
  }

  @override
  Future<void> removeFile(String key) async => files.remove(key);

  /// Como no disco, apaga aos poucos o que havia no começo.
  @override
  Future<void> emptyCache() async {
    final keys = files.keys.toList();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    keys.forEach(files.remove);
  }
}

class FakeImageCacheService implements ImageCacheService {
  int clears = 0;

  /// O que a prancha pediu para guardar no aparelho, uma lista por pedido.
  final List<List<String>> downloads = [];

  @override
  Future<void> downloadAllAsync(Iterable<String> urls) async => downloads.add(urls.toList());

  @override
  ImageProvider imageFor(String url) => NetworkImage(url);

  @override
  Future<void> clearAsync() async => clears++;
}

class FakeCaregiverPinStorage implements CaregiverPinStorage {
  String? pin;

  @override
  Future<String?> readAsync() async => pin;

  @override
  Future<void> writeAsync(String pin) async => this.pin = pin;

  @override
  Future<void> deleteAsync() async => pin = null;
}

class FakeAuthRepository extends AuthRepository {
  String token;

  /// `null`: sessão como a de uma API anterior ao refresh token.
  String? refreshToken;
  DateTime? refreshTokenExpiresAt;

  /// Token de acesso devolvido pelo refresh.
  String renewedToken = 'token-renovado';
  AppException? refreshError;

  /// Chamadas de senha, com os dados enviados.
  final List<String> passwordCalls = [];
  AppException? passwordError;

  bool failRemoval = false;
  bool failSignOut = false;
  int signInCalls = 0;
  final List<bool> signInRemember = [];
  int signUpCalls = 0;
  int removeCalls = 0;
  final List<String> refreshCalls = [];
  final List<String> signOutTokens = [];

  FakeAuthRepository({this.token = 'token-sem-exp'}) : super(Dio());

  User get user => User(
    id: 1,
    username: 'ana',
    email: 'ana@exemplo.com',
    roles: const ['User'],
    token: token,
    refreshToken: refreshToken,
    refreshTokenExpiresAt: refreshTokenExpiresAt,
  );

  @override
  Future<User> refresh(String refreshToken) async {
    refreshCalls.add(refreshToken);
    final error = refreshError;
    if (error != null) throw error;
    return User(
      id: 1,
      username: 'ana',
      email: 'ana@exemplo.com',
      roles: const ['User'],
      token: renewedToken,
      refreshToken: 'renovado-${refreshCalls.length}',
      refreshTokenExpiresAt: DateTime.now().add(const Duration(hours: 12)),
    );
  }

  @override
  Future<void> signOut(String refreshToken) async {
    signOutTokens.add(refreshToken);
    if (failSignOut) throw const AppException('Sem conexão com o servidor.');
  }

  @override
  Future<User> signIn({required String email, required String password, bool remember = false}) async {
    signInCalls++;
    signInRemember.add(remember);
    if (password != correctPassword) throw const AppException('Senha incorreta');
    return user;
  }

  @override
  Future<User> signUp({required String username, required String email, required String password, required String confirmPassword}) async {
    signUpCalls++;
    return user;
  }

  @override
  Future<User> changePassword({required String currentPassword, required String newPassword, String? refreshToken}) async {
    passwordCalls.add('trocar:$currentPassword:$newPassword:$refreshToken');
    return _newSession();
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    passwordCalls.add('pedir:$email');
    if (passwordError case final error?) throw error;
  }

  @override
  Future<User> resetPassword({required String email, required String code, required String newPassword, bool remember = false}) async {
    passwordCalls.add('criar:$email:$code:$newPassword:$remember');
    return _newSession();
  }

  /// Como a API: a troca de senha encerra as sessões e devolve uma nova.
  User _newSession() {
    if (passwordError case final error?) throw error;
    token = 'token-da-senha-nova';
    refreshToken = 'refresh-da-senha-nova';
    refreshTokenExpiresAt = DateTime.now().add(const Duration(days: 30));
    return user;
  }

  @override
  Future<void> removeAccount() async {
    removeCalls++;
    if (failRemoval) throw const AppException('Falha ao remover');
  }
}

class FakeCategoryRepository extends CategoryRepository {
  int calls = 0;
  bool fail = false;

  /// Segura a resposta até completar, como numa rede lenta.
  Completer<void>? gate;
  List<Category> categories = [
    const Category(
      id: 1,
      name: 'Pessoal',
      images: [ImageItem(id: 1, categoryId: 1, userId: 1, name: 'água', url: 'https://imagens.teste/agua.png')],
    ),
  ];

  FakeCategoryRepository() : super(Dio());

  @override
  Future<List<Category>> getAll() async {
    calls++;
    await gate?.future;
    if (fail) throw const AppException('Sem conexão com o servidor.');
    return categories;
  }
}

class FakeImageRepository extends ImageRepository {
  final List<String> calls = [];
  final FakeCategoryRepository? categories;

  FakeImageRepository([this.categories]) : super(Dio());

  @override
  Future<ImageItem> create({required int categoryId, required String name, required File file}) async {
    calls.add('create:$categoryId:$name');
    return ImageItem(id: 2, categoryId: categoryId, userId: 1, name: name, url: 'https://imagens.teste/2.png');
  }

  @override
  Future<ImageItem> update({required int id, required String name, File? file, int? categoryId}) async {
    calls.add(['update', id, name, file == null ? 'sem-arquivo' : 'com-arquivo', ?categoryId].join(':'));
    // Como a API: a mudança aparece na próxima busca de categorias.
    final repository = categories;
    final current = repository?.categories.expand((category) => category.images).where((image) => image.id == id).firstOrNull;
    final updated = ImageItem(
      id: id,
      categoryId: categoryId ?? current?.categoryId ?? ImageItem.personalCategoryId,
      userId: 1,
      name: name,
      url: current?.url ?? 'https://imagens.teste/$id.png',
    );
    if (repository != null && current != null) {
      repository.categories = [
        for (final category in repository.categories)
          Category(
            id: category.id,
            name: category.name,
            images: [
              for (final image in category.images)
                if (image.id != id) image else if (category.id == updated.categoryId) updated,
              if (category.id == updated.categoryId && category.id != current.categoryId) updated,
            ],
          ),
      ];
    }
    return updated;
  }

  @override
  Future<void> remove(int id) async {
    calls.add('remove:$id');
    // Como a API: a imagem some da próxima busca de categorias.
    final repository = categories;
    if (repository == null) return;
    repository.categories = [
      for (final category in repository.categories)
        Category(
          id: category.id,
          name: category.name,
          images: [
            for (final image in category.images)
              if (image.id != id) image,
          ],
        ),
    ];
  }
}

class FakeTtsService implements TtsService {
  final List<String> spoken = [];

  final List<AppSettings> applied = [];

  @override
  Future<void> applySettings(AppSettings settings) async => applied.add(settings);

  @override
  Future<List<TtsVoice>> portugueseVoices() async => const [TtsVoice(name: 'pt-br-x-voz', locale: 'pt-BR')];

  @override
  Future<void> speak(String text) async => spoken.add(text);
}

class Fakes {
  final storage = FakeSessionStorage();
  final auth = FakeAuthRepository();
  final categories = FakeCategoryRepository();
  late final images = FakeImageRepository(categories);
  final tts = FakeTtsService();
  final boardCache = FakeBoardCache();
  final bundledBoard = FakeBundledBoard();
  FakeImageCacheService imageCache = FakeImageCacheService();
  final pinStorage = FakeCaregiverPinStorage();
  final settingsStorage = SettingsStorage.memory();

  List<Override> get overrides => overridesWith();

  /// [imageCache] troca o dublê pelo serviço de verdade.
  List<Override> overridesWith({ImageCacheService? imageCache}) => [
    sessionStorageProvider.overrideWithValue(storage),
    authRepositoryProvider.overrideWithValue(auth),
    categoryRepositoryProvider.overrideWithValue(categories),
    imageRepositoryProvider.overrideWithValue(images),
    ttsServiceProvider.overrideWithValue(tts),
    boardCacheProvider.overrideWithValue(boardCache),
    bundledBoardProvider.overrideWithValue(bundledBoard),
    imageCacheServiceProvider.overrideWithValue(imageCache ?? this.imageCache),
    caregiverPinStorageProvider.overrideWithValue(pinStorage),
    settingsStorageProvider.overrideWithValue(settingsStorage),
  ];

  /// Simula uma sessão salva por uma execução anterior do app.
  void storeSession({DateTime? expiryDate}) {
    storage.value = jsonEncode({'user': auth.user.toJson(), 'expiryDate': (expiryDate ?? DateTime.now().add(const Duration(hours: 1))).toIso8601String()});
  }
}

String jwtWithExp(DateTime exp) {
  String part(Map<String, dynamic> json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'exp': exp.millisecondsSinceEpoch ~/ 1000})}.assinatura';
}
