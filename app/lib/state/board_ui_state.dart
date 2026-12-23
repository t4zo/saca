import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/data/models/image_item.dart';

/// Modo edição da prancha: os toques editam em vez de falar.
final editModeProvider = NotifierProvider<EditModeNotifier, bool>(EditModeNotifier.new);

class EditModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// Categoria escolhida nos filtros (`null`: todas).
final selectedCategoryProvider = NotifierProvider<SelectedCategoryNotifier, int?>(SelectedCategoryNotifier.new);

class SelectedCategoryNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? categoryId) => state = categoryId;
}

/// Frase sendo montada na faixa do topo ("eu" + "quero" + "água").
final phraseProvider = NotifierProvider<PhraseNotifier, List<ImageItem>>(PhraseNotifier.new);

class PhraseNotifier extends Notifier<List<ImageItem>> {
  static const maxLength = 20;

  @override
  List<ImageItem> build() => const [];

  void add(ImageItem image) {
    if (state.length >= maxLength) return;
    state = [...state, image];
  }

  void removeLast() {
    if (state.isNotEmpty) state = state.sublist(0, state.length - 1);
  }

  void clear() => state = const [];

  String get text => state.map((image) => image.name).join(' ');
}
