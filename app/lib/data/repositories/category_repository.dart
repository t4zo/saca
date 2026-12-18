import 'package:dio/dio.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/data/models/category.dart';

class CategoryRepository {
  final Dio _dio;

  CategoryRepository(this._dio);

  Future<List<Category>> getAll() {
    return sendRequest(
      () => _dio.get('/categories'),
      (data) => List<Category>.unmodifiable((data as List).map((category) => Category.fromJson(category as Map<String, dynamic>))),
      fallback: 'Não foi possível carregar as imagens.',
    );
  }
}
