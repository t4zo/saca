import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';

/// Categorias e imagens da prancha.
///
/// Recarrega sozinho quando alguém entra ou sai (as imagens pessoais mudam).
/// Os métodos lançam `AppException` com a mensagem para o usuário.
final boardProvider = AsyncNotifierProvider<BoardNotifier, List<Category>>(BoardNotifier.new, retry: (_, _) => null);

class BoardNotifier extends AsyncNotifier<List<Category>> {
  @override
  Future<List<Category>> build() {
    ref.watch(authProvider.select((auth) => auth.value?.id));
    return ref.read(categoryRepositoryProvider).getAll();
  }

  Future<void> addImage({required String name, required File file}) async {
    await ref.read(imageRepositoryProvider).create(categoryId: ImageItem.personalCategoryId, name: name, file: file);
    await _reloadAfterChange();
  }

  Future<void> updateImage(ImageItem image, {required String name, required File file}) async {
    await ref.read(imageRepositoryProvider).update(id: image.id, name: name, file: file);
    await _reloadAfterChange();
  }

  Future<void> removeImage(ImageItem image) async {
    await ref.read(imageRepositoryProvider).remove(image.id);
    await _reloadAfterChange();
  }

  /// A alteração já foi salva; se recarregar falhar, mantém a lista atual
  /// (o usuário pode puxar para atualizar).
  Future<void> _reloadAfterChange() async {
    try {
      final categories = await ref.read(categoryRepositoryProvider).getAll();
      if (ref.mounted) state = AsyncData(categories);
    } catch (_) {}
  }
}
