import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/repositories/image.repository.dart';
import 'package:saca/services/http.service.dart';

DioException dioError({DioExceptionType type = DioExceptionType.badResponse, int? status, Object? data}) {
  final request = RequestOptions(path: '/teste');
  return DioException(
    requestOptions: request,
    type: type,
    response: status == null ? null : Response(requestOptions: request, statusCode: status, data: data),
  );
}

void main() {
  group('describeError (B3: não pode travar sem resposta do servidor)', () {
    test('sem internet', () {
      expect(HttpService.describeError(dioError(type: DioExceptionType.connectionError)), contains('Sem conexão'));
      expect(HttpService.describeError(dioError(type: DioExceptionType.unknown)), contains('Sem conexão'));
    });

    test('timeout', () {
      expect(HttpService.describeError(dioError(type: DioExceptionType.receiveTimeout)), contains('demorou'));
    });

    test('usa o detail da API quando existe', () {
      expect(HttpService.describeError(dioError(status: 400, data: {'detail': 'Email já cadastrado'})), 'Email já cadastrado');
    });

    test('corpo que não é JSON', () {
      expect(HttpService.describeError(dioError(status: 502, data: '<html>Bad Gateway</html>')), contains('servidor'));
    });

    test('sessão expirada', () {
      expect(HttpService.describeError(dioError(status: 401, data: null)), contains('sessão expirou'));
    });

    test('mensagem padrão', () {
      expect(HttpService.describeError(dioError(status: 400, data: {}), fallback: 'Falhou'), 'Falhou');
      expect(HttpService.describeError(Exception('x'), fallback: 'Falhou'), 'Falhou');
    });
  });

  test('sem token não envia "Bearer null" (B17)', () {
    expect(HttpService.authorized(null).headers, isNull);
    expect(HttpService.authorized('').headers, isNull);
    expect(HttpService.authorized('abc').headers, {HttpHeaders.authorizationHeader: 'Bearer abc'});
  });

  test('tipo MIME das imagens (B15)', () {
    expect(ImageRepository.imageSubtypeFor('jpg'), 'jpeg');
    expect(ImageRepository.imageSubtypeFor('JPEG'), 'jpeg');
    expect(ImageRepository.imageSubtypeFor('png'), 'png');
    expect(ImageRepository.imageSubtypeFor('heic'), 'heic');
  });
}
