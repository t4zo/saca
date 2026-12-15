import 'package:dio/dio.dart';
import 'package:saca/http_response.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/services/http.service.dart';
import 'package:saca/view-models/signin.viewmodel.dart';
import 'package:saca/view-models/signup.viewmodel.dart';

class UserRepository {
  late final HttpService _httpService;

  UserRepository({String? baseUrl}) {
    _httpService = HttpService(path: '/auth', baseUrl: baseUrl);
  }

  Future<HttpResponse<User>> signInAsync(SignInViewModel model) async {
    try {
      final response = await _httpService.dio.post('/signin', data: {
        'email': model.email,
        'password': model.password,
        'remember': false,
      });

      if (response.statusCode == 200) {
        return HttpResponse(response: User.fromJson(response.data));
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível entrar. Confira email e senha.');
    }
  }

  Future<HttpResponse<User>> signUpAsync(SignUpViewModel model) async {
    try {
      final response = await _httpService.dio.post('/signup', data: {
        'username': model.username,
        'email': model.email,
        'password': model.password,
        'confirmPassword': model.confirmPassword,
        // Mantido por compatibilidade com a API atual. A API NÃO deve confiar
        // neste campo: o papel do usuário tem de ser definido no servidor.
        'roles': ['User'],
      });

      if (response.statusCode == 200) {
        return HttpResponse(response: User.fromJson(response.data));
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível criar a conta.');
    }
  }

  Future<HttpResponse<String>> removeAsync(User user) async {
    try {
      final response = await _httpService.dio.delete('/user', options: HttpService.authorized(user.token));

      if (response.statusCode == 200) {
        return HttpResponse(response: 'Conta removida com sucesso.');
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível remover a conta.');
    }
  }
}
