import 'dart:io';
import 'package:http_parser/http_parser.dart';

import 'package:dio/dio.dart';
import 'package:saca/constants/http.constants.dart';
import 'package:saca/constants/validation.constants.dart';
import 'package:saca/models/image.model.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/services/http.service.dart';
import 'package:saca/view-models/image.viewmodel.dart';
import 'package:saca/models/http_response.dart';

class ImageRepository {
  late HttpService _httpService;

  ImageRepository() {
    _httpService = HttpService();
    _httpService.dio!.options.baseUrl += '/images';
  }

  Future<HttpResponse<Image>> createAsync(User user, ImageViewModel imageViewModel) async {
    try {
      imageViewModel.id = 0;
      var ext = imageViewModel.file!.path.split('.').last;
      var mediaType = new MediaType("image", ext);
      var filename = '${imageViewModel.name}.$ext';

      var bytes = await imageViewModel.file!.readAsBytes();
      var file = MultipartFile.fromBytes(bytes, filename: filename, contentType: mediaType);

      final response = await _httpService.dio!.post('',
          data: FormData.fromMap({
            'file': file,
            'categoryId': imageViewModel.categoryId,
            'resizeWidth': 110,
            'resizeHeight': 150,
            'compress': false,
          }),
          options: Options(
            contentType: ContentType.json.mimeType,
            headers: {
              HttpHeaders.authorizationHeader: 'Bearer ${user.token}',
            },
          ));

      if (response.statusCode == 200) {
        return HttpResponse(response: Image.fromJson(response.data));
      }

      return HttpResponse(error: DioError(error: HttpConstants.CODE_NOT_200, requestOptions: RequestOptions(path: _httpService.dio!.options.baseUrl)));
    } on DioError catch (error) {
      return HttpResponse(error: error, errorMessage: FieldConstants.INVALID);
    }
  }

  Future<HttpResponse<Image>> updateAsync(User user, ImageViewModel imageViewModel) async {
    try {
      var ext = imageViewModel.file!.path.split('.').last;
      var mediaType = new MediaType("image", ext);
      var filename = '${imageViewModel.name}.$ext';

      var bytes = await imageViewModel.file!.readAsBytes();
      var file = MultipartFile.fromBytes(bytes, filename: filename, contentType: mediaType);

      final response = await _httpService.dio!.put('/${imageViewModel.id}',
          data: FormData.fromMap({
            'file': file,
            'resizeWidth': 110,
            'resizeHeight': 150,
            'compress': false,
          }),
          options: Options(
            contentType: ContentType.json.mimeType,
            headers: {HttpHeaders.authorizationHeader: 'Bearer ${user.token}'},
          ));

      if (response.statusCode == 200) {
        return HttpResponse(response: Image.fromJson(response.data));
      }

      return HttpResponse(
          error:
              DioError(error: HttpConstants.CODE_NOT_200, requestOptions: RequestOptions(path: '${_httpService.dio!.options.baseUrl}/${imageViewModel.id}')));
    } on DioError catch (error) {
      return HttpResponse(error: error, errorMessage: FieldConstants.INVALID);
    }
  }

  Future<HttpResponse<Image>> removeAsync(User user, Image image) async {
    try {
      final response = await _httpService.dio!.delete('/${image.id}',
          options: Options(
            contentType: ContentType.json.mimeType,
            headers: {HttpHeaders.authorizationHeader: 'Bearer ${user.token}'},
          ));

      if (response.statusCode == 200) {
        return HttpResponse(response: Image.fromJson(response.data));
      }

      return HttpResponse(
          error: DioError(error: HttpConstants.CODE_NOT_200, requestOptions: RequestOptions(path: '${_httpService.dio!.options.baseUrl}/${image.id}')));
    } on DioError catch (error) {
      return HttpResponse(error: error, errorMessage: FieldConstants.INVALID);
    }
  }
}
