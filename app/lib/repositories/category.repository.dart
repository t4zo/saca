import 'package:dio/dio.dart';
import 'package:saca/http_response.dart';
import 'package:saca/models/category.model.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/services/http.service.dart';

class CategoryRepository {
  late final HttpService _httpService;

  CategoryRepository({String? baseUrl}) {
    _httpService = HttpService(path: '/categories', baseUrl: baseUrl);
  }

  Future<HttpResponse<List<Category>>> getAllAsync(User? user) async {
    try {
      final response = await _httpService.dio.get('', options: HttpService.authorized(user?.token));

      if (response.statusCode == 200) {
        final categories = (response.data as List).map((category) => Category.fromJson(category)).toList();
        return HttpResponse(response: categories);
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível carregar as imagens.');
    }
  }
}
