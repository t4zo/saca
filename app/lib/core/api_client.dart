import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:saca/core/app_exception.dart';

/// Cria o único cliente HTTP do app.
Dio createApiClient({required String baseUrl, required AuthInterceptor authInterceptor}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      responseType: ResponseType.json,
      contentType: ContentType.json.toString(),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 60),
    ),
  );

  dio.interceptors.add(authInterceptor.._dio = dio);

  if (kDebugMode) {
    // Sem cabeçalhos e sem corpo, para não registrar token nem senha.
    dio.interceptors.add(LogInterceptor(requestHeader: false, responseHeader: false, logPrint: (line) => debugPrint('$line')));
  }

  return dio;
}

/// Injeta o token nas requisições. Quando a API recusa o token enviado (401),
/// pede um novo ao [onUnauthorized] (que renova a sessão) e repete a
/// requisição uma vez com ele.
class AuthInterceptor extends Interceptor {
  /// Em `Options.extra`: a requisição vai sem token e um 401 nela não renova
  /// a sessão (login, refresh, signout).
  static const anonymous = 'anonymous';
  static const _retried = 'authRetried';

  final String? Function() readToken;

  /// Recebe o token recusado e devolve um token válido para repetir a
  /// requisição, ou `null` se a sessão não puder ser renovada.
  final Future<String?> Function(String rejectedToken) onUnauthorized;

  late Dio _dio;

  AuthInterceptor({required this.readToken, required this.onUnauthorized});

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = readToken();
    // Na repetição, o token novo já está no cabeçalho
    final isRetry = options.extra[_retried] == true;
    if (options.extra[anonymous] != true && !isRetry && token != null && token.isNotEmpty) {
      options.headers[HttpHeaders.authorizationHeader] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    // Só conta como sessão recusada se a requisição foi feita com token
    // (um 401 no login significa só "senha errada").
    final header = options.headers[HttpHeaders.authorizationHeader];
    if (err.response?.statusCode != 401 || header is! String || !header.startsWith('Bearer ') || options.extra[_retried] == true) {
      handler.next(err);
      return;
    }

    final token = await onUnauthorized(header.substring('Bearer '.length));
    if (token == null) {
      handler.next(err);
      return;
    }

    try {
      final data = options.data;
      final retry = options.copyWith(
        // Um FormData já enviado não pode ser reenviado: vai uma cópia
        data: data is FormData ? data.clone() : data,
        headers: {...options.headers, HttpHeaders.authorizationHeader: 'Bearer $token'},
        extra: {...options.extra, _retried: true},
      );
      handler.resolve(await _dio.fetch<dynamic>(retry));
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }
}

/// Executa uma requisição e converte o resultado ou a falha.
/// Lança sempre [AppException] em caso de erro.
Future<T> sendRequest<T>(Future<Response<dynamic>> Function() request, T Function(dynamic data) parse, {required String fallback}) async {
  final Response<dynamic> response;
  try {
    response = await request();
  } on DioException catch (error) {
    throw AppException.fromDio(error, fallback: fallback);
  }

  final status = response.statusCode ?? 0;
  if (status < 200 || status >= 300) {
    throw AppException('Resposta inesperada do servidor (código $status).', statusCode: status);
  }

  try {
    return parse(response.data);
  } on Object {
    throw const AppException('O servidor enviou uma resposta inválida.');
  }
}
