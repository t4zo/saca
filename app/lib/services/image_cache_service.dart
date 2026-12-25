import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

/// Imagens da prancha guardadas em disco, para continuarem aparecendo sem
/// internet. Ficam até um ano sem uso antes de serem apagadas.
class ImageCacheService {
  static final _cacheManager = CacheManager(Config('sacaImages', stalePeriod: const Duration(days: 365), maxNrOfCacheObjects: 2000));

  ImageProvider imageFor(String url) => CachedNetworkImageProvider(url, cacheKey: cacheKeyOf(url), cacheManager: _cacheManager);

  /// Host do S3 com a região (`.s3.us-east-1.amazonaws.com`).
  static final _regionalHost = RegExp(r'^(https?://[^/]+\.s3)[.-][a-z0-9-]+(\.amazonaws\.com/)');

  /// Identifica a imagem no cache: a URL pública dela, sem a assinatura do S3.
  ///
  /// Uma URL pré-assinada (`X-Amz-...`) muda a cada consulta à API, mas o arquivo
  /// é o mesmo; sem isso, cada atualização da prancha baixaria tudo de novo e a
  /// cópia offline se perderia. O SDK da AWS também assina com a região no host,
  /// que a URL pública da API não tem: ela sai da chave, para as imagens
  /// guardadas pela URL pública continuarem valendo. URLs sem assinatura ficam
  /// como estão.
  static String cacheKeyOf(String url) {
    final query = url.indexOf('?');
    if (query < 0 || !url.substring(query).toLowerCase().contains('x-amz-signature=')) return url;
    return url.substring(0, query).replaceFirstMapped(_regionalHost, (host) => '${host[1]}${host[2]}');
  }

  Future<void> clearAsync() async {
    try {
      await _cacheManager.emptyCache();
    } catch (_) {}
  }
}
