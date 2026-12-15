import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

/// Imagens da prancha guardadas em disco, para continuarem aparecendo sem
/// internet. Ficam até um ano sem uso antes de serem apagadas.
class ImageCacheService {
  static final _cacheManager = CacheManager(Config('sacaImages', stalePeriod: const Duration(days: 365), maxNrOfCacheObjects: 2000));

  ImageProvider imageFor(String url) => CachedNetworkImageProvider(url, cacheManager: _cacheManager);

  /// O arquivo da imagem, do cache ou baixado agora.
  Future<File> fileFor(String url) => _cacheManager.getSingleFile(url);

  Future<void> clearAsync() async {
    try {
      await _cacheManager.emptyCache();
    } catch (_) {}
  }
}
