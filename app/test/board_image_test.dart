import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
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

void main() {
  late Fakes fakes;

  setUp(() {
    FailingImage.loads = 0;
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
}
