import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

/// Imagens da prancha guardadas em disco, para continuarem aparecendo sem
/// internet. Ficam até um ano sem uso antes de serem apagadas.
class ImageCacheService {
  static final _defaultCacheManager = CacheManager(Config('sacaImages', stalePeriod: const Duration(days: 365), maxNrOfCacheObjects: 2000));

  final BaseCacheManager _cacheManager;

  /// [cacheManager] troca o cache em disco (testes).
  ImageCacheService({BaseCacheManager? cacheManager}) : _cacheManager = cacheManager ?? _defaultCacheManager;

  /// Início do endereço das imagens embutidas no app (`asset:assets/board/sim.png`).
  static const _assetScheme = 'asset:';

  /// Muda a cada [clearAsync], para um download em andamento não trazer de volta
  /// a foto de quem acabou de sair da conta.
  int _clears = 0;

  ImageProvider imageFor(String url) => url.startsWith(_assetScheme)
      ? AssetImage(url.substring(_assetScheme.length))
      : CachedNetworkImageProvider(url, cacheKey: cacheKeyOf(url), cacheManager: _cacheManager);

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

  /// Baixa as imagens que ainda não estão no aparelho, uma de cada vez.
  ///
  /// A grade só carrega as imagens que aparecem na tela; sem isto, as que ninguém
  /// chegou a ver não abririam sem internet. Uma falha não impede as outras, e o
  /// que faltar é baixado na próxima atualização da prancha.
  Future<void> downloadAllAsync(Iterable<String> urls) async {
    final clears = _clears;
    for (final url in urls) {
      if (clears != _clears) return;
      if (url.startsWith(_assetScheme)) continue;
      final key = cacheKeyOf(url);
      try {
        if (await _cacheManager.getFileFromCache(key) == null) await _cacheManager.downloadFile(url, key: key);
        if (clears != _clears) await _cacheManager.removeFile(key);
      } catch (_) {}
    }
  }

  Future<void> clearAsync() async {
    _clears++;
    try {
      await _cacheManager.emptyCache();
    } catch (_) {}
  }
}
