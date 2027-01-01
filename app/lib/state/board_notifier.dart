import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/data/models/board.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';

/// Categorias e imagens da prancha.
///
/// Funciona sem internet: abre na hora com a última cópia salva no aparelho
/// ou, na primeira vez, com a prancha básica embutida no app, e atualiza da API
/// em segundo plano.
/// Recarrega sozinho quando alguém entra ou sai (as imagens pessoais mudam).
/// Os métodos lançam `AppException` com a mensagem para o usuário.
final boardProvider = AsyncNotifierProvider<BoardNotifier, Board>(BoardNotifier.new, retry: (_, _) => null);

class BoardNotifier extends AsyncNotifier<Board> {
  /// Muda a cada `build`, para descartar respostas de uma busca antiga
  /// (de antes de alguém entrar ou sair).
  int _generation = 0;
  int? _userId;

  @override
  Future<Board> build() async {
    final generation = ++_generation;
    _userId = ref.watch(authProvider.select((auth) => auth.value?.id));

    final bundled = ref.read(bundledBoardProvider);
    final cached = await ref.read(boardCacheProvider).readAsync(_userId);
    final saved = cached == null ? await bundled.readAsync() : await bundled.withBundledImagesAsync(cached);
    if (saved == null) return Board(categories: await _fetchAsync());

    unawaited(_refreshInBackgroundAsync(generation));
    return Board(categories: saved, isFromCache: true);
  }

  /// Busca na API, atualiza a cópia salva e guarda no aparelho, em segundo plano,
  /// as imagens que não vêm com o app. Lança `AppException` se a busca falhar.
  Future<List<Category>> _fetchAsync() async {
    final userId = _userId;
    final generation = _generation;
    final bundled = ref.read(bundledBoardProvider);
    final fetched = await ref.read(categoryRepositoryProvider).getAll();
    await ref.read(boardCacheProvider).writeAsync(userId, fetched);
    final categories = await bundled.withBundledImagesAsync(fetched);
    // Alguém entrou ou saiu durante a busca: estas imagens não são mais as da tela
    if (ref.mounted && generation == _generation) {
      final urls = [
        for (final category in categories)
          for (final image in category.images) image.url,
      ];
      unawaited(ref.read(imageCacheServiceProvider).downloadAllAsync(urls));
    }
    return categories;
  }

  Future<void> _refreshInBackgroundAsync(int generation) async {
    try {
      final categories = await _fetchAsync();
      if (ref.mounted && generation == _generation) _setCategories(categories);
    } catch (_) {
      // Sem internet: continua mostrando o que já está no aparelho (`isFromCache`).
    }
  }

  void _setCategories(List<Category> categories) {
    final hidden = state.value?.hiddenImageIds ?? const <int>{};
    state = AsyncData(Board(categories: categories, hiddenImageIds: hidden));
  }

  /// Puxar para atualizar. Se falhar, mantém o que está na tela e lança o erro.
  Future<void> refresh() async {
    final generation = _generation;
    final categories = await _fetchAsync();
    if (ref.mounted && generation == _generation) _setCategories(categories);
  }

  Future<void> addImage({required String name, required File file, required int categoryId}) async {
    await ref.read(imageRepositoryProvider).create(categoryId: categoryId, name: name, file: file);
    await _reloadAfterChange();
  }

  /// Sem [file] e sem [categoryId], só renomeia.
  Future<void> updateImage(ImageItem image, {required String name, File? file, int? categoryId}) async {
    await ref.read(imageRepositoryProvider).update(id: image.id, name: name, file: file, categoryId: categoryId);
    await _reloadAfterChange();
  }

  /// Remove na hora, sem "Desfazer".
  Future<void> removeImage(ImageItem image) async {
    await ref.read(imageRepositoryProvider).remove(image.id);
    await _reloadAfterChange();
  }

  /// Primeiro passo da remoção com "Desfazer": a imagem some da tela, mas
  /// só é apagada na API em [commitRemoval].
  void hideImage(ImageItem image) => _setHidden(image.id, hidden: true);

  void undoRemoval(ImageItem image) => _setHidden(image.id, hidden: false);

  /// Apaga na API a imagem escondida por [hideImage]. Se falhar, ela volta.
  Future<void> commitRemoval(ImageItem image) async {
    try {
      await ref.read(imageRepositoryProvider).remove(image.id);
    } catch (_) {
      if (ref.mounted) _setHidden(image.id, hidden: false);
      rethrow;
    }
    await _reloadAfterChange();
    if (ref.mounted) _setHidden(image.id, hidden: false);
  }

  void _setHidden(int imageId, {required bool hidden}) {
    final board = state.value;
    if (board == null) return;
    state = AsyncData(board.copyWith(hiddenImageIds: hidden ? {...board.hiddenImageIds, imageId} : ({...board.hiddenImageIds}..remove(imageId))));
  }

  /// A alteração já foi salva; se recarregar falhar, mantém a lista atual
  /// (o usuário pode puxar para atualizar).
  Future<void> _reloadAfterChange() async {
    try {
      await refresh();
    } catch (_) {}
  }
}
