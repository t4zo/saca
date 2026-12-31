import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/services/bundled_board.dart';

const _apiSeed = '../api/src/Data/Seed';

List<Map<String, dynamic>> _readSeed(String file) =>
    (json.decode(File('$_apiSeed/Json/$file').readAsStringSync().replaceFirst('\uFEFF', '')) as List).cast<Map<String, dynamic>>();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a prancha embutida é a mesma que a API distribui', () async {
    final board = await BundledBoard().readAsync();
    final categories = {for (final category in _readSeed('00Categories.json')) category['Id']: category['Name']};
    final shared = _readSeed('01Images.json').where((image) => image['UserId'] == null);

    expect(board, isNotNull);
    expect(
      [
        for (final category in board!)
          for (final image in category.images) (image.id, image.name, category.id, category.name, image.url),
      ],
      unorderedEquals([
        for (final image in shared) (image['Id'], image['Name'], image['CategoryId'], categories[image['CategoryId']], 'asset:assets/board/${image['File']}'),
      ]),
    );
    for (final image in shared) {
      expect(File('assets/board/${image['File']}').readAsBytesSync(), File('$_apiSeed/Images/${image['File']}').readAsBytesSync(), reason: '${image['File']}');
    }
  });

  group('usa a imagem embutida no lugar da que viria da API', () {
    const bucket = 'https://bucket.s3.amazonaws.com';

    Future<String> shownFor(String url, {int? userId}) async {
      final categories = [
        Category(
          id: 6,
          name: 'Social',
          images: [ImageItem(id: 99, categoryId: 6, userId: userId, name: 'Oi', url: url)],
        ),
      ];
      final image = (await BundledBoard().withBundledImagesAsync(categories)).single.images.single;
      expect((image.id, image.categoryId, image.userId, image.name), (99, 6, userId, 'Oi'));
      return image.url;
    }

    test('quando é o mesmo arquivo, em qualquer endereço', () async {
      expect(await shownFor('$bucket/shared/prancha-1/oi.png'), 'asset:assets/board/oi.png');
      expect(await shownFor('$bucket/shared/prancha-1/oi.png?X-Amz-Signature=aaa'), 'asset:assets/board/oi.png');
      expect(await shownFor('http://localhost:9090/saca-local/dev/shared/prancha-1/oi.png'), 'asset:assets/board/oi.png');
    });

    // A API mantém as imagens antigas para os apps até a 0.4.2 (docs/SIMBOLOS.md)
    test('quando é a versão antiga de uma palavra da prancha', () async {
      final old = _readSeed('01Images.json').where((image) => (image['Id'] as int) <= 18);
      for (final image in old) {
        final file = image['Name'] == 'Pode ajudar?' ? 'podes-ajudar.png' : image['File'];
        expect(await shownFor('$bucket/shared/$file'), 'asset:assets/board/${image['File']}');
      }
      expect(old, hasLength(18));
    });

    test('mas não quando a imagem é outra', () async {
      for (final url in [
        '$bucket/shared/0b5cbb0e-6b1c-4f0e-9f0a-1f2d3c4b5a69.png', // Incluída pelo Superuser
        '$bucket/shared/prancha-2/oi.png', // De uma prancha mais nova que o app
        '$bucket/users/7/oi.png',
      ]) {
        expect(await shownFor(url), url);
      }
      expect(await shownFor('$bucket/shared/prancha-1/oi.png', userId: 7), '$bucket/shared/prancha-1/oi.png');
    });

    test('a versão é a mesma da API', () {
      final seed = File('$_apiSeed/Models/ImagesSeed.cs').readAsStringSync();
      expect(seed, contains('BoardFolder = "prancha-${BundledBoard.version}"'));
    });
  });

  test('as imagens embutidas são compartilhadas: ninguém as edita', () async {
    final board = await BundledBoard().readAsync();

    expect(board, isNotNull);
    expect(board!.expand((category) => category.images).where((image) => image.isEditable || image.userId != null || image.categoryId == 1), isEmpty);
  });
}
