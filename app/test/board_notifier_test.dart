import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/providers.dart';

import 'fakes.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
  });

  test('carrega as imagens uma vez e recarrega ao entrar e ao sair', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    await container.read(authProvider.future);

    expect((await container.read(boardProvider.future)).allImages.single.name, 'água');
    expect(fakes.categories.calls, 1);

    await container.read(authProvider.notifier).signIn(email: 'ana@exemplo.com', password: correctPassword);
    await container.read(boardProvider.future);
    expect(fakes.categories.calls, 2);

    await container.read(authProvider.notifier).signOut();
    await container.read(boardProvider.future);
    expect(fakes.categories.calls, 3);

    subscription.close();
  });

  test('adicionar e remover imagem chamam a API e atualizam a lista', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    await container.read(boardProvider.future);
    final board = container.read(boardProvider.notifier);

    await board.addImage(name: 'suco', file: File('suco.png'));
    expect(fakes.images.calls, ['create:1:suco']);
    expect(fakes.categories.calls, 2);

    final image = (await container.read(boardProvider.future)).allImages.first;
    await board.removeImage(image);
    expect(fakes.images.calls.last, 'remove:${image.id}');
    expect(fakes.categories.calls, 3);

    subscription.close();
  });

  test('erro ao carregar fica no estado, sem novas tentativas automáticas', () async {
    fakes.categories.fail = true;
    final subscription = container.listen(boardProvider, (_, _) {});

    await expectLater(container.read(boardProvider.future), throwsA(anything));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(container.read(boardProvider).hasError, isTrue);
    expect(fakes.categories.calls, 1);
    subscription.close();
  });
}
