import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/repositories/auth_repository.dart';
import 'package:saca/data/repositories/image_repository.dart';

/// Responde sempre com [status] e guarda os cabeçalhos recebidos.
class FakeAdapter implements HttpClientAdapter {
  final int status;
  final Object? body;
  Map<String, dynamic>? lastHeaders;
  RequestOptions? lastRequest;
  int requests = 0;

  FakeAdapter(this.status, [this.body]);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests++;
    lastHeaders = options.headers;
    lastRequest = options;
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

/// Como a API: 200 só para [validToken], 401 para qualquer outro.
/// Guarda os tokens e os corpos recebidos.
class TokenAdapter implements HttpClientAdapter {
  final String validToken;
  final List<String?> tokens = [];
  final List<String> bodies = [];

  TokenAdapter({required this.validToken});

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final header = options.headers[HttpHeaders.authorizationHeader] as String?;
    tokens.add(header?.substring('Bearer '.length));
    if (requestStream != null) bodies.add(utf8.decode(await requestStream.expand((chunk) => chunk).toList(), allowMalformed: true));

    return ResponseBody.fromString(
      '{}',
      header == 'Bearer $validToken' ? 200 : 401,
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
    Dio dioWith(HttpClientAdapter adapter, {String? token, Future<String?> Function(String rejectedToken)? onUnauthorized}) {
      final dio = createApiClient(
        baseUrl: 'https://api.teste',
        authInterceptor: AuthInterceptor(readToken: () => token, onUnauthorized: onUnauthorized ?? (_) async => null),
      );
      dio.httpClientAdapter = adapter;
      return dio;
    }

    test('envia o token só quando há sessão e a rota não é anônima', () async {
      final adapter = FakeAdapter(200, []);
      await dioWith(adapter).get('/categories');
      expect(adapter.lastHeaders!.containsKey(HttpHeaders.authorizationHeader), isFalse);

      await dioWith(adapter, token: 'abc').get('/categories');
      expect(adapter.lastHeaders![HttpHeaders.authorizationHeader], 'Bearer abc');

      await dioWith(adapter, token: 'abc').post('/auth/refresh', options: Options(extra: {AuthInterceptor.anonymous: true}));
      expect(adapter.lastHeaders!.containsKey(HttpHeaders.authorizationHeader), isFalse);
    });

    test('401 com token: renova a sessão e repete a requisição com o token novo', () async {
      final adapter = TokenAdapter(validToken: 'novo');
      final rejected = <String>[];
      final dio = dioWith(
        adapter,
        token: 'velho',
        onUnauthorized: (token) async {
          rejected.add(token);
          return 'novo';
        },
      );

      final response = await dio.get<dynamic>('/categories');

      expect(response.statusCode, 200);
      expect(rejected, ['velho']);
      expect(adapter.tokens, ['velho', 'novo']);
    });

    test('a repetição de um upload reenvia o arquivo', () async {
      final adapter = TokenAdapter(validToken: 'novo');
      final dio = dioWith(adapter, token: 'velho', onUnauthorized: (_) async => 'novo');
      final formData = FormData.fromMap({'name': 'água', 'file': MultipartFile.fromBytes(utf8.encode('imagem'), filename: 'agua.png')});

      final response = await dio.put<dynamic>('/images/1', data: formData);

      expect(response.statusCode, 200);
      expect(adapter.tokens, ['velho', 'novo']);
      expect(adapter.bodies.last, contains('imagem'));
    });

    test('sem renovação possível, o 401 chega ao chamador', () async {
      var calls = 0;
      final dio = dioWith(
        FakeAdapter(401),
        token: 'abc',
        onUnauthorized: (_) async {
          calls++;
          return null;
        },
      );

      await expectLater(dio.get('/categories'), throwsA(isA<DioException>()));
      expect(calls, 1);
    });

    test('se o token novo também for recusado, não tenta de novo', () async {
      var calls = 0;
      final adapter = FakeAdapter(401);
      final dio = dioWith(
        adapter,
        token: 'abc',
        onUnauthorized: (_) async {
          calls++;
          return 'novo';
        },
      );

      await expectLater(dio.get('/categories'), throwsA(isA<DioException>()));
      expect(calls, 1);
      expect(adapter.requests, 2);
    });

    test('401 sem token (login com senha errada) não renova a sessão', () async {
      var calls = 0;
      final dio = dioWith(
        FakeAdapter(401),
        onUnauthorized: (_) async {
          calls++;
          return 'novo';
        },
      );
      await expectLater(dio.post('/auth/signin'), throwsA(isA<DioException>()));

      final logged = dioWith(
        FakeAdapter(401),
        token: 'abc',
        onUnauthorized: (_) async {
          calls++;
          return 'novo';
        },
      );
      await expectLater(logged.post('/auth/signin', options: Options(extra: {AuthInterceptor.anonymous: true})), throwsA(isA<DioException>()));
      expect(calls, 0);
    });
  });

  // Rotas e campos de api/openapi.json
  test('AuthRepository: rotas de senha da API', () async {
    final user = {'id': 1, 'username': 'ana', 'email': 'ana@exemplo.com', 'roles': <String>[], 'token': 'novo'};
    final adapter = FakeAdapter(200, user);
    final dio = createApiClient(
      baseUrl: 'https://api.teste/v0',
      authInterceptor: AuthInterceptor(readToken: () => 'abc', onUnauthorized: (_) async => null),
    )..httpClientAdapter = adapter;
    final auth = AuthRepository(dio);
    String sent() => '${adapter.lastRequest!.method} ${adapter.lastRequest!.uri.path}';
    bool withToken() => adapter.lastHeaders!.containsKey(HttpHeaders.authorizationHeader);

    expect((await auth.changePassword(currentPassword: 'a', newPassword: 'b', refreshToken: 'r')).token, 'novo');
    expect(sent(), 'PUT /v0/auth/password');
    expect(adapter.lastRequest!.data, {'currentPassword': 'a', 'newPassword': 'b', 'refreshToken': 'r'});
    expect(withToken(), isTrue);

    await auth.requestPasswordReset('ana@exemplo.com');
    expect(sent(), 'POST /v0/auth/password/forgot');
    expect(adapter.lastRequest!.data, {'email': 'ana@exemplo.com'});
    expect(withToken(), isFalse);

    expect((await auth.resetPassword(email: 'e', code: 'c', newPassword: 'n', remember: true)).token, 'novo');
    expect(sent(), 'POST /v0/auth/password/reset');
    expect(adapter.lastRequest!.data, {'email': 'e', 'code': 'c', 'newPassword': 'n', 'remember': true});
    expect(withToken(), isFalse);
  });

  test('ImageRepository: só envia a categoria ao atualizar quando ela muda', () async {
    final adapter = FakeAdapter(200, {'id': 7, 'categoryId': 3, 'userId': 1, 'name': 'correr', 'url': 'https://imagens.teste/7.png'});
    final repository = ImageRepository(Dio()..httpClientAdapter = adapter);
    Map<String, String> sent() => Map.fromEntries((adapter.lastRequest!.data as FormData).fields);

    await repository.update(id: 7, name: 'correr');
    expect(sent(), {'name': 'correr'});

    await repository.update(id: 7, name: 'correr', categoryId: 3);
    expect(sent(), {'name': 'correr', 'categoryId': '3'});
  });

  test('sendRequest aceita qualquer 2xx (signout responde 204)', () async {
    final dio = Dio()..httpClientAdapter = FakeAdapter(204);
    await sendRequest(() => dio.post('https://api.teste/auth/signout'), (_) {}, fallback: 'Falhou');
  });

  test('AppException guarda o status HTTP para distinguir sessão recusada de falta de internet', () {
    expect(AppException.fromDio(dioError(status: 401), fallback: 'Falhou').statusCode, 401);
    expect(AppException.fromDio(dioError(status: 400, data: {'detail': 'Token inválido'}), fallback: 'Falhou').statusCode, 400);
    expect(AppException.fromDio(dioError(type: DioExceptionType.connectionError), fallback: 'Falhou').statusCode, isNull);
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
