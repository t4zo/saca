import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:saca/data/models/category.dart';

/// Última prancha baixada, guardada em disco para abrir sem internet.
///
/// Há um arquivo para quem não entrou e um para cada usuário, porque as
/// imagens pessoais só aparecem para o dono da conta.
class BoardCache {
  final Future<Directory> Function() _baseDirectory;

  /// [baseDirectory] troca a pasta do app (testes).
  BoardCache({Future<Directory> Function()? baseDirectory}) : _baseDirectory = baseDirectory ?? getApplicationSupportDirectory;

  Future<Directory> _directoryAsync() async => Directory('${(await _baseDirectory()).path}/board_cache');

  Future<File> _fileAsync(int? userId) async => File('${(await _directoryAsync()).path}/board_${userId ?? 'anon'}.json');

  Future<List<Category>?> readAsync(int? userId) async {
    try {
      final file = await _fileAsync(userId);
      if (!file.existsSync()) return null;
      final data = json.decode(await file.readAsString()) as List;
      return List.unmodifiable(data.map((category) => Category.fromJson(category as Map<String, dynamic>)));
    } catch (_) {
      return null; // Cache ilegível: é como não ter cache.
    }
  }

  Future<void> writeAsync(int? userId, List<Category> categories) async {
    try {
      final file = await _fileAsync(userId);
      await file.parent.create(recursive: true);
      await file.writeAsString(json.encode(categories.map((category) => category.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> deleteAsync(int? userId) async {
    try {
      final file = await _fileAsync(userId);
      if (file.existsSync()) await file.delete();
    } catch (_) {}
  }
}
