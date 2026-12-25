import 'package:flutter_test/flutter_test.dart';
import 'package:saca/services/image_cache_service.dart';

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
}
