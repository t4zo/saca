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

  dio.interceptors.add(authInterceptor);

  if (kDebugMode) {
    // Sem cabeçalhos e sem corpo, para não registrar token nem senha.
    dio.interceptors.add(LogInterceptor(requestHeader: false, responseHeader: false, logPrint: (line) => debugPrint('$line')));
  }

  return dio;
}

/// Injeta o token nas requisições e avisa quando a API recusa a sessão (401).
class AuthInterceptor extends Interceptor {
  final String? Function() readToken;
  final void Function() onUnauthorized;

  AuthInterceptor({required this.readToken, required this.onUnauthorized});

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = readToken();
    if (token != null && token.isNotEmpty) {
      options.headers[HttpHeaders.authorizationHeader] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // Só conta como sessão expirada se a requisição foi feita com token
    // (um 401 no login significa só "senha errada").
    final sentToken = err.requestOptions.headers.containsKey(HttpHeaders.authorizationHeader);
    if (err.response?.statusCode == 401 && sentToken) onUnauthorized();
    handler.next(err);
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

  if (response.statusCode != 200) {
    throw AppException('Resposta inesperada do servidor (código ${response.statusCode}).');
  }

  try {
    return parse(response.data);
  } on Object {
    throw const AppException('O servidor enviou uma resposta inválida.');
  }
}
