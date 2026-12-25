import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

/// Imagens da prancha guardadas em disco, para continuarem aparecendo sem
/// internet. Ficam até um ano sem uso antes de serem apagadas.
class ImageCacheService {
  static final _cacheManager = CacheManager(Config('sacaImages', stalePeriod: const Duration(days: 365), maxNrOfCacheObjects: 2000));

  ImageProvider imageFor(String url) => CachedNetworkImageProvider(url, cacheKey: cacheKeyOf(url), cacheManager: _cacheManager);

  /// Identifica a imagem no cache: a URL sem a assinatura do S3.
  ///
  /// Uma URL pré-assinada (`X-Amz-...`) muda a cada consulta à API, mas o arquivo
  /// é o mesmo; sem isso, cada atualização da prancha baixaria tudo de novo e a
  /// cópia offline se perderia. URLs sem assinatura ficam como estão, e por isso
  /// as imagens já guardadas continuam valendo.
  static String cacheKeyOf(String url) {
    final query = url.indexOf('?');
    if (query < 0 || !url.substring(query).toLowerCase().contains('x-amz-signature=')) return url;
    return url.substring(0, query);
  }

  Future<void> clearAsync() async {
    try {
      await _cacheManager.emptyCache();
    } catch (_) {}
  }
}
