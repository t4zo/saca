import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

  test('as imagens embutidas são compartilhadas: ninguém as edita', () async {
    final board = await BundledBoard().readAsync();

    expect(board, isNotNull);
    expect(board!.expand((category) => category.images).where((image) => image.isEditable || image.userId != null || image.categoryId == 1), isEmpty);
  });
}
