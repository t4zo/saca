import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:saca/data/models/category.dart';

/// Prancha básica que vem dentro do app, para a primeira abertura sem internet.
///
/// São as mesmas palavras e imagens que a API distribui (veja
/// `docs/SIMBOLOS.md`). Ela nunca é gravada como cópia salva: a próxima abertura
/// tenta a API de novo.
class BundledBoard {
  static const _asset = 'assets/board/board.json';

  Future<List<Category>?> readAsync() async {
    try {
      final data = json.decode(await rootBundle.loadString(_asset)) as List;
      return List.unmodifiable(data.map((category) => Category.fromJson(category as Map<String, dynamic>)));
    } catch (_) {
      return null; // Quem chama mostra o erro da API.
    }
  }
}
