import 'package:flutter_test/flutter_test.dart';
import 'package:saca/services/image_cache_service.dart';

void main() {
  const url = 'https://bucket.s3.amazonaws.com/users/7/agua.jpg';
  String signed(String signature) => '$url?X-Amz-Expires=900&X-Amz-Date=20261225T120000Z&X-Amz-Signature=$signature';

  test('URLs assinadas da mesma imagem têm a mesma chave da URL pública', () {
    expect(ImageCacheService.cacheKeyOf(signed('aaa')), url);
    expect(ImageCacheService.cacheKeyOf(signed('bbb')), url);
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
}
