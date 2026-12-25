import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/image_cache_service.dart';
import 'package:saca/ui/board/board_image.dart';

import 'fakes.dart';

/// Imagem cujo download falha sempre; conta as tentativas.
class FailingImage extends ImageProvider<FailingImage> {
  static int loads = 0;

  final String url;

  const FailingImage(this.url);

  @override
  Future<FailingImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(FailingImage key, ImageDecoderCallback decode) {
    loads++;
    return OneFrameImageStreamCompleter(Future<ImageInfo>.error(Exception('servidor de imagens fora do ar')));
  }

  @override
  bool operator ==(Object other) => other is FailingImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class FailingImageCache extends FakeImageCacheService {
  @override
  ImageProvider imageFor(String url) => FailingImage(url);
}

/// Download que só termina quando o teste manda. Como a imagem de verdade, é
/// igual a outra da mesma chave de cache, mesmo com outra assinatura na URL.
class PendingImage extends ImageProvider<PendingImage> {
  static final List<String> loads = [];
  static final Map<String, Completer<ImageInfo>> downloads = {};

  final String url;

  const PendingImage(this.url);

  String get _key => ImageCacheService.cacheKeyOf(url);

  @override
  Future<PendingImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PendingImage key, ImageDecoderCallback decode) {
    loads.add(url);
    return OneFrameImageStreamCompleter((downloads[url] = Completer<ImageInfo>()).future);
  }

  static void fail(String url) => downloads[url]!.completeError(Exception('403'));

  @override
  bool operator ==(Object other) => other is PendingImage && other._key == _key;

  @override
  int get hashCode => _key.hashCode;
}

class PendingImageCache extends FakeImageCacheService {
  @override
  ImageProvider imageFor(String url) => PendingImage(url);
}

void main() {
  late Fakes fakes;

  setUp(() {
    FailingImage.loads = 0;
    PendingImage.loads.clear();
    PendingImage.downloads.clear();
    // O cache de imagens do Flutter é global: não pode passar de um teste para outro
    imageCache
      ..clear()
      ..clearLiveImages();
    fakes = Fakes()..imageCache = FailingImageCache();
  });

  Future<ProviderContainer> pumpImage(WidgetTester tester) async {
    final container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: BoardImage(url: 'https://imagens.teste/agua.png')),
      ),
    );
    await tester.pump();
    return container;
  }

  test('esperas crescentes, até um minuto', () {
    expect([for (var failures = 1; failures <= 6; failures++) BoardImage.retryDelay(failures).inSeconds], [5, 10, 20, 40, 60, 60]);
  });

  testWidgets('tenta baixar de novo sozinha, esperando mais a cada falha', (tester) async {
    await pumpImage(tester);
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
    expect(FailingImage.loads, 1);

    await tester.pump(const Duration(seconds: 4));
    expect(FailingImage.loads, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(FailingImage.loads, 2);

    // A segunda espera é maior
    await tester.pump(const Duration(seconds: 9));
    expect(FailingImage.loads, 2);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(FailingImage.loads, 3);
  });

  testWidgets('a prancha atualizada pela API faz tentar na hora', (tester) async {
    final container = await pumpImage(tester);
    expect(FailingImage.loads, 1);

    await container.read(boardProvider.notifier).refresh();
    // Bem antes da primeira espera (5 s): só a atualização explica a nova tentativa
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(FailingImage.loads, 2);
  });

  group('URL assinada nova para a mesma imagem', () {
    const expired = 'https://bucket.s3.us-east-1.amazonaws.com/a.png?X-Amz-Signature=vencida';
    const renewed = 'https://bucket.s3.us-east-1.amazonaws.com/a.png?X-Amz-Signature=nova';

    setUp(() => fakes.imageCache = PendingImageCache());

    Future<void> pumpUrl(WidgetTester tester, ProviderContainer container, String url) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: BoardImage(url: url)),
        ),
      );
      await tester.pump();
    }

    /// Falha o download de [url] e espera [wait] depois que a falha aparece.
    Future<void> failAndWait(WidgetTester tester, String url, Duration wait) async {
      PendingImage.fail(url);
      await tester.pump(); // Entrega o erro
      await tester.pump(); // Mostra o ícone e agenda a nova tentativa
      await tester.pump(wait);
      await tester.pump();
    }

    testWidgets('chega durante o download: se a antiga falhar, usa a nova na hora', (tester) async {
      final container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
      await pumpUrl(tester, container, expired);
      await pumpUrl(tester, container, renewed);
      // A antiga ainda pode dar certo: não baixa duas vezes
      expect(PendingImage.loads, [expired]);

      await failAndWait(tester, expired, const Duration(milliseconds: 10));

      expect(PendingImage.loads, [expired, renewed]);
      expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    });

    testWidgets('as falhas da URL antiga não aumentam a espera da nova', (tester) async {
      final container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
      await pumpUrl(tester, container, expired);
      // Três falhas da antiga: a quarta espera seria de 40 s
      for (final wait in [5, 10, 20]) {
        await failAndWait(tester, expired, Duration(seconds: wait));
      }
      expect(PendingImage.loads, [expired, expired, expired, expired]);

      await pumpUrl(tester, container, renewed);
      await failAndWait(tester, expired, const Duration(milliseconds: 10));
      expect(PendingImage.loads.last, renewed);

      // Se a nova também falhar (sem internet), recomeça da primeira espera
      await failAndWait(tester, renewed, const Duration(seconds: 4));
      expect(PendingImage.loads, hasLength(5));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(PendingImage.loads, hasLength(6));
    });
  });
}
