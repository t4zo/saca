import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';

/// Prancha básica que vem dentro do app (veja `docs/SIMBOLOS.md`).
///
/// É a prancha da primeira abertura sem internet. Ela nunca é gravada como cópia
/// salva: a próxima abertura tenta a API de novo. Os símbolos dela também
/// aparecem no lugar dos mesmos símbolos da API, sem precisar baixar nada.
class BundledBoard {
  static const _asset = 'assets/board/board.json';

  /// Versão dos símbolos embutidos: o número da `BoardFolder` da API.
  static const version = 1;

  /// Imagem compartilhada da prancha no S3. As de antes das versões ficam direto
  /// em `shared/`.
  static final _sharedFile = RegExp(r'/shared/(?:prancha-(\d+)/)?([^/]+)$');

  /// Arquivos que mudaram de nome: o antigo e o de agora.
  static const _renamed = {'podes-ajudar.png': 'pode-ajudar.png'};

  Future<List<Category>?> readAsync() async {
    try {
      final data = json.decode(await rootBundle.loadString(_asset)) as List;
      return List.unmodifiable(data.map((category) => Category.fromJson(category as Map<String, dynamic>)));
    } catch (_) {
      return null; // Quem chama mostra o erro da API.
    }
  }

  /// As mesmas categorias, com o símbolo embutido no lugar da imagem da API quando
  /// ele é o mesmo ou mais novo. As outras (pessoais, incluídas pelo Superuser ou de
  /// uma prancha mais nova que o app) ficam como vieram.
  Future<List<Category>> withBundledImagesAsync(List<Category> categories) async {
    final bundled = await readAsync();
    if (bundled == null) return categories;

    final assets = {
      for (final category in bundled)
        for (final image in category.images) image.url.split('/').last: image.url,
    };
    return List.unmodifiable([
      for (final category in categories)
        Category(id: category.id, name: category.name, images: List.unmodifiable([for (final image in category.images) _withAsset(image, assets)])),
    ]);
  }

  static ImageItem _withAsset(ImageItem image, Map<String, String> assets) {
    final match = image.userId == null ? _sharedFile.firstMatch(Uri.tryParse(image.url)?.path ?? '') : null;
    if (match == null || int.parse(match[1] ?? '0') > version) return image;

    final asset = assets[_renamed[match[2]] ?? match[2]];
    if (asset == null) return image;
    return ImageItem(id: image.id, categoryId: image.categoryId, userId: image.userId, name: image.name, url: asset);
  }
}
