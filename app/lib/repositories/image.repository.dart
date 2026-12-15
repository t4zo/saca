import 'dart:io';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';
import 'package:saca/http_response.dart';
import 'package:saca/models/image.model.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/services/http.service.dart';
import 'package:saca/view-models/image.viewmodel.dart';

class ImageRepository {
  late final HttpService _httpService;

  ImageRepository({String? baseUrl}) {
    _httpService = HttpService(path: '/images', baseUrl: baseUrl);
  }

  Future<HttpResponse<Image>> createAsync(User user, ImageViewModel imageViewModel) async {
    try {
      final formData = FormData.fromMap({
        'file': await _toMultipartFile(imageViewModel),
        'categoryId': imageViewModel.categoryId,
        'resizeWidth': 110,
        'resizeHeight': 150,
        'compress': false,
      });

      final response = await _httpService.dio.post('', data: formData, options: HttpService.authorized(user.token));

      if (response.statusCode == 200) {
        return HttpResponse(response: Image.fromJson(response.data));
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível salvar a imagem.');
    }
  }

  Future<HttpResponse<Image>> updateAsync(User user, ImageViewModel imageViewModel) async {
    try {
      final formData = FormData.fromMap({
        'file': await _toMultipartFile(imageViewModel),
        'resizeWidth': 110,
        'resizeHeight': 150,
        'compress': false,
      });

      final response = await _httpService.dio.put('/${imageViewModel.id}', data: formData, options: HttpService.authorized(user.token));

      if (response.statusCode == 200) {
        return HttpResponse(response: Image.fromJson(response.data));
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível atualizar a imagem.');
    }
  }

  Future<HttpResponse<Image>> removeAsync(User user, Image image) async {
    try {
      final response = await _httpService.dio.delete('/${image.id}', options: HttpService.authorized(user.token));

      if (response.statusCode == 200) {
        return HttpResponse(response: Image.fromJson(response.data));
      }

      return HttpService.unexpectedStatus(response);
    } on DioException catch (error) {
      return HttpService.failure(error, fallback: 'Não foi possível remover a imagem.');
    }
  }

  /// Monta o arquivo do upload com o tipo MIME correto (ex.: `image/jpeg`, e não `image/jpg`).
  /// O `Content-Type` multipart (com o boundary) é definido pelo próprio Dio.
  static Future<MultipartFile> _toMultipartFile(ImageViewModel imageViewModel) async {
    final File file = imageViewModel.file!;
    final ext = file.path.split('.').last.toLowerCase();
    final bytes = await file.readAsBytes();

    return MultipartFile.fromBytes(
      bytes,
      filename: '${imageViewModel.name}.$ext',
      contentType: MediaType('image', imageSubtypeFor(ext)),
    );
  }

  static String imageSubtypeFor(String extension) {
    switch (extension.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'jpeg';
      case 'png':
        return 'png';
      case 'gif':
        return 'gif';
      case 'webp':
        return 'webp';
      case 'heic':
        return 'heic';
      case 'heif':
        return 'heif';
      default:
        return 'jpeg';
    }
  }
}
