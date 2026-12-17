import 'package:dio/dio.dart';

/// Erro com uma mensagem pronta para mostrar ao usuário.
///
/// Os repositórios convertem qualquer falha de rede ou de resposta nesta
/// exceção, então a interface só precisa exibir [message].
class AppException implements Exception {
  final String message;

  /// Código HTTP da resposta de erro. `null` quando o servidor nem respondeu
  /// (sem internet, timeout).
  final int? statusCode;

  const AppException(this.message, {this.statusCode});

  /// Converte um erro do Dio. Nunca lança exceção, mesmo sem resposta do
  /// servidor (offline, timeout) ou com um corpo que não é JSON.
  factory AppException.fromDio(DioException error, {required String fallback}) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const AppException('O servidor demorou para responder. Tente novamente.');
      case DioExceptionType.connectionError:
        return const AppException('Sem conexão com o servidor. Verifique sua internet.');
      case DioExceptionType.badCertificate:
        return const AppException('Não foi possível estabelecer uma conexão segura com o servidor.');
      default:
        break;
    }

    final response = error.response;
    if (response == null) return const AppException('Sem conexão com o servidor. Verifique sua internet.');

    final status = response.statusCode ?? 0;
    final data = response.data;
    if (data is Map && data['detail'] is String && (data['detail'] as String).isNotEmpty) {
      return AppException(data['detail'] as String, statusCode: status);
    }

    if (status == 401) return AppException('Sua sessão expirou. Entre novamente.', statusCode: status);
    if (status == 403) return AppException('Você não tem permissão para esta ação.', statusCode: status);
    if (status >= 500) return AppException('O servidor está com problemas. Tente novamente mais tarde.', statusCode: status);
    return AppException(fallback, statusCode: status);
  }

  /// Mensagem para qualquer erro: a de uma [AppException] ou [fallback].
  static String messageOf(Object error, {String fallback = 'Algo deu errado. Tente novamente.'}) {
    return error is AppException ? error.message : fallback;
  }

  @override
  String toString() => message;
}
