import 'package:dio/dio.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/data/models/user.dart';

class AuthRepository {
  /// Rotas que não usam o token de acesso (e cujo 401 não renova a sessão).
  static final _anonymous = Options(extra: {AuthInterceptor.anonymous: true});

  final Dio _dio;

  AuthRepository(this._dio);

  /// Com [remember] a sessão dura 30 dias; sem ele, 12 horas.
  Future<User> signIn({required String email, required String password, bool remember = false}) {
    return sendRequest(
      () => _dio.post('/auth/signin', data: {'email': email, 'password': password, 'remember': remember}, options: _anonymous),
      (data) => User.fromJson(data as Map<String, dynamic>),
      fallback: 'Não foi possível entrar. Confira email e senha.',
    );
  }

  /// Cria a conta. A API já devolve a sessão, sem precisar entrar depois.
  Future<User> signUp({required String username, required String email, required String password, required String confirmPassword}) {
    return sendRequest(
      () => _dio.post(
        '/auth/signup',
        data: {
          'username': username,
          'email': email,
          'password': password,
          'confirmPassword': confirmPassword,
          // Mantido por compatibilidade com a API atual. A API NÃO deve confiar
          // neste campo: o papel do usuário tem de ser definido no servidor.
          'roles': ['User'],
        },
        options: _anonymous,
      ),
      (data) => User.fromJson(data as Map<String, dynamic>),
      fallback: 'Não foi possível criar a conta.',
    );
  }

  /// Troca o refresh token por um novo par de tokens (o antigo deixa de valer).
  Future<User> refresh(String refreshToken) {
    return sendRequest(
      () => _dio.post('/auth/refresh', data: {'refreshToken': refreshToken}, options: _anonymous),
      (data) => User.fromJson(data as Map<String, dynamic>),
      fallback: 'Sua sessão expirou. Entre novamente.',
    );
  }

  /// Encerra a sessão na API: o refresh token deixa de valer.
  Future<void> signOut(String refreshToken) {
    return sendRequest(
      () => _dio.post('/auth/signout', data: {'refreshToken': refreshToken}, options: _anonymous),
      (_) {},
      fallback: 'Não foi possível encerrar a sessão.',
    );
  }

  Future<void> removeAccount() {
    return sendRequest(() => _dio.delete('/auth/user'), (_) {}, fallback: 'Não foi possível remover a conta.');
  }
}
