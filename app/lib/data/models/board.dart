import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';

/// O que a prancha mostra.
class Board {
  final List<Category> categories;

  /// Mostrando a cópia salva no aparelho: a busca na API ainda não
  /// terminou ou falhou (sem internet).
  final bool isFromCache;

  /// Imagens removidas que ainda podem ser recuperadas com "Desfazer".
  final Set<int> hiddenImageIds;

  const Board({required this.categories, this.isFromCache = false, this.hiddenImageIds = const {}});

  /// Imagens visíveis, na ordem das categorias; só as de [categoryId], se informado.
  List<ImageItem> images({int? categoryId}) => [
    for (final category in categories)
      if (categoryId == null || category.id == categoryId)
        for (final image in category.images)
          if (!hiddenImageIds.contains(image.id)) image,
  ];

  /// Categorias que têm alguma imagem visível (para os filtros).
  List<Category> get visibleCategories => [
    for (final category in categories)
      if (category.images.any((image) => !hiddenImageIds.contains(image.id))) category,
  ];

  /// O filtro aberto na tela: [categoryId], ou `null` ("Todas") quando a categoria
  /// escolhida ficou sem imagens ou quando só há uma, e os filtros não aparecem.
  int? openFilter(int? categoryId) {
    final visible = visibleCategories;
    return visible.length > 1 && visible.any((category) => category.id == categoryId) ? categoryId : null;
  }

  Board copyWith({bool? isFromCache, Set<int>? hiddenImageIds}) =>
      Board(categories: categories, isFromCache: isFromCache ?? this.isFromCache, hiddenImageIds: hiddenImageIds ?? this.hiddenImageIds);
}
