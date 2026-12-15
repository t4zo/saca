import 'dart:io';

import 'package:dio/dio.dart';
import 'package:saca/environment.dart';
import 'package:saca/http_response.dart';

class HttpService {
  late final Dio _dio;

  /// [path] é somado à URL base da API (ex.: `/auth`).
  /// [baseUrl] substitui a `API_URL` do ambiente (útil em testes).
  HttpService({String path = '', String? baseUrl}) {
    _dio = Dio(BaseOptions(
      baseUrl: (baseUrl ?? Environment.apiUrl) + path,
      responseType: ResponseType.json,
      contentType: ContentType.json.toString(),
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 60),
    ));
  }

  Dio get dio => _dio;

  /// Opções com o cabeçalho de autorização, enviado só quando há token.
  static Options authorized(String? token) {
    if (token == null || token.isEmpty) return Options();
    return Options(headers: {HttpHeaders.authorizationHeader: 'Bearer $token'});
  }

  /// Converte um erro de requisição numa mensagem para o usuário.
  /// Nunca lança exceção, mesmo sem resposta do servidor (offline, timeout).
  static String describeError(Object error, {String fallback = 'Não foi possível concluir a operação. Tente novamente.'}) {
    if (error is! DioException) return fallback;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'O servidor demorou para responder. Tente novamente.';
      case DioExceptionType.connectionError:
        return 'Sem conexão com o servidor. Verifique sua internet.';
      case DioExceptionType.badCertificate:
        return 'Não foi possível estabelecer uma conexão segura com o servidor.';
      default:
        break;
    }

    final response = error.response;
    if (response == null) return 'Sem conexão com o servidor. Verifique sua internet.';

    final data = response.data;
    if (data is Map && data['detail'] is String && (data['detail'] as String).isNotEmpty) {
      return data['detail'] as String;
    }

    final status = response.statusCode ?? 0;
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Você não tem permissão para esta ação.';
    if (status >= 500) return 'O servidor está com problemas. Tente novamente mais tarde.';
    return fallback;
  }

  static HttpResponse<T> failure<T>(Object error, {String? fallback}) {
    return HttpResponse<T>(
      error: error,
      errorMessage: fallback == null ? describeError(error) : describeError(error, fallback: fallback),
    );
  }

  static HttpResponse<T> unexpectedStatus<T>(Response response) {
    return HttpResponse<T>(
      error: 'HTTP ${response.statusCode}',
      errorMessage: 'Resposta inesperada do servidor (código ${response.statusCode}).',
    );
  }
}
