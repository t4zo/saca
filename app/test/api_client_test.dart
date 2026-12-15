import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/repositories/image_repository.dart';

/// Responde sempre com [status] e guarda os cabeçalhos recebidos.
class FakeAdapter implements HttpClientAdapter {
  final int status;
  final Object? body;
  Map<String, dynamic>? lastHeaders;

  FakeAdapter(this.status, [this.body]);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    lastHeaders = options.headers;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DioException dioError({DioExceptionType type = DioExceptionType.badResponse, int? status, Object? data}) {
  final request = RequestOptions(path: '/teste');
  return DioException(
    requestOptions: request,
    type: type,
    response: status == null ? null : Response(requestOptions: request, statusCode: status, data: data),
  );
}

void main() {
  group('AppException.fromDio (não pode travar sem resposta do servidor)', () {
    String message(DioException error) => AppException.fromDio(error, fallback: 'Falhou').message;

    test('sem internet e timeout', () {
      expect(message(dioError(type: DioExceptionType.connectionError)), contains('Sem conexão'));
      expect(message(dioError(type: DioExceptionType.unknown)), contains('Sem conexão'));
      expect(message(dioError(type: DioExceptionType.receiveTimeout)), contains('demorou'));
    });

    test('detail da API, corpo não JSON, 401 e mensagem padrão', () {
      expect(message(dioError(status: 400, data: {'detail': 'Email já cadastrado'})), 'Email já cadastrado');
      expect(message(dioError(status: 502, data: '<html>Bad Gateway</html>')), contains('servidor'));
      expect(message(dioError(status: 401)), contains('sessão expirou'));
      expect(message(dioError(status: 400, data: {})), 'Falhou');
    });
  });

  group('AuthInterceptor', () {
    Dio dioWith(FakeAdapter adapter, {String? token, void Function()? onUnauthorized}) {
      final dio = createApiClient(
        baseUrl: 'https://api.teste',
        authInterceptor: AuthInterceptor(readToken: () => token, onUnauthorized: onUnauthorized ?? () {}),
      );
      dio.httpClientAdapter = adapter;
      return dio;
    }

    test('envia o token só quando há sessão', () async {
      final adapter = FakeAdapter(200, []);
      await dioWith(adapter).get('/categories');
      expect(adapter.lastHeaders!.containsKey(HttpHeaders.authorizationHeader), isFalse);

      await dioWith(adapter, token: 'abc').get('/categories');
      expect(adapter.lastHeaders![HttpHeaders.authorizationHeader], 'Bearer abc');
    });

    test('401 numa requisição autenticada encerra a sessão; sem token, não', () async {
      var unauthorized = 0;

      await expectLater(dioWith(FakeAdapter(401), token: 'abc', onUnauthorized: () => unauthorized++).get('/categories'), throwsA(isA<DioException>()));
      expect(unauthorized, 1);

      await expectLater(dioWith(FakeAdapter(401), onUnauthorized: () => unauthorized++).post('/auth/signin'), throwsA(isA<DioException>()));
      expect(unauthorized, 1);
    });
  });

  test('sendRequest converte respostas inválidas em AppException', () async {
    final dio = Dio()..httpClientAdapter = FakeAdapter(200, {'inesperado': true});
    await expectLater(sendRequest(() => dio.get('https://api.teste/x'), (data) => (data as List).length, fallback: 'Falhou'), throwsA(isA<AppException>()));
  });

  test('tipo MIME das imagens', () {
    expect(ImageRepository.imageSubtypeFor('jpg'), 'jpeg');
    expect(ImageRepository.imageSubtypeFor('JPEG'), 'jpeg');
    expect(ImageRepository.imageSubtypeFor('png'), 'png');
    expect(ImageRepository.imageSubtypeFor('heic'), 'heic');
  });
}
