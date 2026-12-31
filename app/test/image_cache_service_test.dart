import 'dart:async';

import 'package:file/memory.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/services/image_cache_service.dart';

/// Cache em memória, no lugar do disco e da rede.
class _MemoryCacheManager extends Fake implements BaseCacheManager {
  final Map<String, FileInfo> files = {};
  final List<String> downloads = [];
  final Set<String> unavailable = {};

  /// Segura os downloads até completar.
  Completer<void>? gate;

  FileInfo _file(String url) => FileInfo(MemoryFileSystem().file('imagem.png'), FileSource.Online, DateTime(2030), url);

  @override
  Future<FileInfo?> getFileFromCache(String key, {bool ignoreMemCache = false}) async => files[key];

  @override
  Future<FileInfo> downloadFile(String url, {String? key, Map<String, String>? authHeaders, bool force = false}) async {
    downloads.add(url);
    await gate?.future;
    if (unavailable.contains(url)) throw Exception('sem conexão');
    return files[key ?? url] = _file(url);
  }

  @override
  Future<void> removeFile(String key) async => files.remove(key);

  @override
  Future<void> emptyCache() async => files.clear();
}

void main() {
  const url = 'https://bucket.s3.amazonaws.com/users/7/agua.jpg';

  // Formato real do SDK da AWS usado pela API: ele assina com a região no
  // endereço, e a URL pública sai sem ela
  String signed(String signature, {String host = 'bucket.s3.us-east-1.amazonaws.com'}) =>
      'https://$host/users/7/agua.jpg?X-Amz-Expires=900&X-Amz-Algorithm=AWS4-HMAC-SHA256'
      '&X-Amz-Credential=AKIAEXEMPLO%2F20261225%2Fus-east-1%2Fs3%2Faws4_request&X-Amz-Date=20261225T120000Z'
      '&X-Amz-SignedHeaders=host&X-Amz-Signature=$signature';

  test('URLs assinadas da mesma imagem têm a mesma chave da URL pública', () {
    expect(ImageCacheService.cacheKeyOf(signed('aaa')), url);
    expect(ImageCacheService.cacheKeyOf(signed('bbb')), url);
  });

  test('a região no endereço do S3 não muda a chave', () {
    for (final host in ['bucket.s3.amazonaws.com', 'bucket.s3.sa-east-1.amazonaws.com', 'bucket.s3-sa-east-1.amazonaws.com']) {
      expect(ImageCacheService.cacheKeyOf(signed('aaa', host: host)), url);
    }
    // Outro bucket ou outro serviço compatível com o S3 continua sendo outro endereço
    expect(ImageCacheService.cacheKeyOf(signed('aaa', host: 'outro.s3.us-east-1.amazonaws.com')), 'https://outro.s3.amazonaws.com/users/7/agua.jpg');
    expect(ImageCacheService.cacheKeyOf(signed('aaa', host: 's3.exemplo.com')), 'https://s3.exemplo.com/users/7/agua.jpg');
  });

  test('URLs sem assinatura do S3 ficam como estão', () {
    expect(ImageCacheService.cacheKeyOf(url), url);
    expect(ImageCacheService.cacheKeyOf('$url?versao=2'), '$url?versao=2');
  });

  testWidgets('a assinatura nova não troca a imagem, mas outro arquivo troca', (tester) async {
    final service = ImageCacheService();

    expect(service.imageFor(signed('aaa')), service.imageFor(signed('bbb')));
    expect(service.imageFor(signed('aaa')), service.imageFor(url));
    expect(service.imageFor(signed('aaa')), isNot(service.imageFor('https://bucket.s3.amazonaws.com/users/7/pao.jpg')));
  });

  test('imagem embutida no app vem do próprio app, e não da internet', () {
    expect(ImageCacheService().imageFor('asset:assets/board/sim.png'), const AssetImage('assets/board/sim.png'));
  });

  group('guardar a prancha inteira no aparelho', () {
    late _MemoryCacheManager cache;
    late ImageCacheService service;

    setUp(() {
      cache = _MemoryCacheManager();
      service = ImageCacheService(cacheManager: cache);
    });

    test('baixa só o que falta, com a mesma chave usada na tela', () async {
      await service.downloadAllAsync([signed('aaa'), 'https://b/pao.png', 'asset:assets/board/sim.png']);
      expect(cache.files.keys, [url, 'https://b/pao.png']);

      await service.downloadAllAsync([signed('bbb'), 'https://b/pao.png', 'https://b/bolo.png']);
      expect(cache.downloads, [signed('aaa'), 'https://b/pao.png', 'https://b/bolo.png']);
    });

    test('uma imagem que falha não impede as outras', () async {
      cache.unavailable.add('https://b/pao.png');

      await service.downloadAllAsync(['https://b/pao.png', 'https://b/bolo.png']);

      expect(cache.files.keys, ['https://b/bolo.png']);
    });

    test('sair da conta no meio não deixa fotos no aparelho', () async {
      cache.gate = Completer();
      final download = service.downloadAllAsync(['https://b/foto.png', 'https://b/outra.png']);
      await pumpEventQueue();

      await service.clearAsync();
      cache.gate!.complete();
      await download;

      expect(cache.files, isEmpty);
      expect(cache.downloads, ['https://b/foto.png']);
    });
  });
}
