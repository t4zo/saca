import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';

import 'fakes.dart';

/// Deixa terminar as buscas que rodam em segundo plano.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
  });

  test('carrega as imagens e recarrega ao entrar e ao sair', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    await container.read(authProvider.future);

    expect((await container.read(boardProvider.future)).images().single.name, 'água');
    expect(fakes.categories.calls, 1);

    await container.read(authProvider.notifier).signIn(email: 'ana@exemplo.com', password: correctPassword);
    await container.read(boardProvider.future);
    expect(fakes.categories.calls, 2);

    await container.read(authProvider.notifier).signOut();
    await container.read(boardProvider.future);
    await settle();
    expect(fakes.categories.calls, 3);

    subscription.close();
  });

  test('sem internet, abre com a cópia salva e avisa que está offline', () async {
    fakes.boardCache.saved[null] = [
      const Category(
        id: 2,
        name: 'Comida',
        images: [ImageItem(id: 9, categoryId: 2, userId: null, name: 'pão', url: 'https://imagens.teste/pao.png')],
      ),
    ];
    fakes.categories.fail = true;
    final subscription = container.listen(boardProvider, (_, _) {});

    final board = await container.read(boardProvider.future);
    await settle();

    expect(board.images().single.name, 'pão');
    expect(container.read(boardProvider).value!.isFromCache, isTrue);
    expect(fakes.categories.calls, 1, reason: 'tentou atualizar em segundo plano');
    subscription.close();
  });

  test('com a cópia salva, abre na hora e troca pela versão da API', () async {
    fakes.boardCache.saved[null] = const [Category(id: 2, name: 'Antiga', images: [])];
    final subscription = container.listen(boardProvider, (_, _) {});

    expect((await container.read(boardProvider.future)).isFromCache, isTrue);
    await settle();

    final board = container.read(boardProvider).value!;
    expect(board.isFromCache, isFalse);
    expect(board.images().single.name, 'água');
    expect(fakes.boardCache.saved[null], fakes.categories.categories, reason: 'a cópia salva foi atualizada');
    subscription.close();
  });

  test('sair apaga a cópia offline das imagens pessoais', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    await container.read(authProvider.notifier).signIn(email: 'ana@exemplo.com', password: correctPassword);
    await container.read(boardProvider.future);
    expect(fakes.boardCache.saved.containsKey(1), isTrue);

    await container.read(authProvider.notifier).signOut();
    expect(fakes.boardCache.saved.containsKey(1), isFalse);
    expect(fakes.imageCache.clears, 1);
    subscription.close();
  });

  test('adicionar e remover imagem chamam a API e atualizam a lista', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    await container.read(boardProvider.future);
    final board = container.read(boardProvider.notifier);

    await board.addImage(name: 'suco', file: File('suco.png'));
    expect(fakes.images.calls, ['create:1:suco']);
    expect(fakes.categories.calls, 2);

    final image = (await container.read(boardProvider.future)).images().first;
    await board.removeImage(image);
    expect(fakes.images.calls.last, 'remove:${image.id}');
    expect(fakes.categories.calls, 3);

    subscription.close();
  });

  test('renomear não reenvia o arquivo e atualiza a lista', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    final image = (await container.read(boardProvider.future)).images().single;

    await container.read(boardProvider.notifier).updateImage(image, name: 'suco');

    expect(fakes.images.calls, ['update:1:suco:sem-arquivo']);
    expect((await container.read(boardProvider.future)).images().single.name, 'suco');
    subscription.close();
  });

  test('remover com "Desfazer": some na hora e só apaga na API ao confirmar', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    final image = (await container.read(boardProvider.future)).images().single;
    final board = container.read(boardProvider.notifier);

    board.hideImage(image);
    expect(container.read(boardProvider).value!.images(), isEmpty);
    board.undoRemoval(image);
    expect(container.read(boardProvider).value!.images(), [image]);
    expect(fakes.images.calls, isEmpty);

    board.hideImage(image);
    await board.commitRemoval(image);
    expect(fakes.images.calls, ['remove:1']);
    expect(container.read(boardProvider).value!.images(), isEmpty);
    subscription.close();
  });

  group('primeira abertura', () {
    setUp(() {
      fakes.bundledBoard.categories = const [
        Category(
          id: 6,
          name: 'Social',
          images: [ImageItem(id: 25, categoryId: 6, userId: null, name: 'Sim', url: 'asset:assets/board/sim.png')],
        ),
      ];
    });

    test('sem internet, fica com a prancha embutida e tenta a API de novo ao atualizar', () async {
      fakes.categories.fail = true;
      final subscription = container.listen(boardProvider, (_, _) {});

      expect((await container.read(boardProvider.future)).images().single.name, 'Sim');
      await settle();
      expect(container.read(boardProvider).value!.isFromCache, isTrue);
      expect(fakes.boardCache.saved, isEmpty, reason: 'a prancha embutida não vira a cópia salva');

      fakes.categories.fail = false;
      await container.read(boardProvider.notifier).refresh();
      expect(container.read(boardProvider).value!.images().single.name, 'água');
      expect(container.read(boardProvider).value!.isFromCache, isFalse);
      subscription.close();
    });

    test('com a rede lenta, não espera a API para mostrar a prancha', () async {
      final gate = fakes.categories.gate = Completer();
      final subscription = container.listen(boardProvider, (_, _) {});

      final board = await container.read(boardProvider.future).timeout(const Duration(seconds: 1));
      expect(board.images().single.name, 'Sim');

      gate.complete();
      await settle();
      expect(container.read(boardProvider).value!.images().single.name, 'água');
      subscription.close();
    });
  });

  test('guarda no aparelho todas as imagens da prancha que veio da API', () async {
    final subscription = container.listen(boardProvider, (_, _) {});
    await container.read(boardProvider.future);
    expect(fakes.imageCache.downloads, [
      ['https://imagens.teste/agua.png'],
    ]);

    // Também quando a prancha chega em segundo plano ou ao puxar para atualizar
    await container.read(boardProvider.notifier).refresh();
    expect(fakes.imageCache.downloads, hasLength(2));
    subscription.close();
  });

  test('erro ao carregar (sem cópia salva nem embutida) fica no estado, sem novas tentativas', () async {
    fakes.categories.fail = true;
    final subscription = container.listen(boardProvider, (_, _) {});

    await expectLater(container.read(boardProvider.future), throwsA(anything));
    await settle();

    expect(container.read(boardProvider).hasError, isTrue);
    expect(fakes.categories.calls, 1);
    subscription.close();
  });
}
