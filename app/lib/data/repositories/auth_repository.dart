import 'package:dio/dio.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/data/models/user.dart';

class AuthRepository {
  final Dio _dio;

  AuthRepository(this._dio);

  Future<User> signIn({required String email, required String password}) {
    return sendRequest(
      () => _dio.post('/auth/signin', data: {'email': email, 'password': password, 'remember': false}),
      (data) => User.fromJson(data as Map<String, dynamic>),
      fallback: 'Não foi possível entrar. Confira email e senha.',
    );
  }

  Future<void> signUp({required String username, required String email, required String password, required String confirmPassword}) {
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
      ),
      (_) {},
      fallback: 'Não foi possível criar a conta.',
    );
  }

  Future<void> removeAccount() {
    return sendRequest(() => _dio.delete('/auth/user'), (_) {}, fallback: 'Não foi possível remover a conta.');
  }
}
