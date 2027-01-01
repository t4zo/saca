import 'dart:io';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';
import 'package:saca/core/api_client.dart';
import 'package:saca/data/models/image_item.dart';

class ImageRepository {
  /// Maior lado das imagens, em pixels: a maior da prancha tem 220 pontos de
  /// largura, e as telas atuais usam até 3 pixels por ponto.
  static const maxImageSize = 600;

  /// Tamanho em que o servidor guarda as imagens (ele não amplia as menores).
  static const _resize = {'resizeWidth': maxImageSize, 'resizeHeight': maxImageSize, 'compress': false};

  /// Mesmo limite da API.
  static const maxNameLength = 50;

  final Dio _dio;

  ImageRepository(this._dio);

  Future<ImageItem> create({required int categoryId, required String name, required File file}) async {
    final formData = FormData.fromMap({'file': await _toMultipartFile(name, file), 'name': name, 'categoryId': categoryId, ..._resize});

    return sendRequest(
      () => _dio.post('/images', data: formData),
      (data) => ImageItem.fromJson(data as Map<String, dynamic>),
      fallback: 'Não foi possível salvar a imagem.',
    );
  }

  /// Atualiza o nome e, se informados, a imagem e a categoria. Sem [file], o
  /// arquivo atual não é reenviado nem recomprimido.
  Future<ImageItem> update({required int id, required String name, File? file, int? categoryId}) async {
    final formData = FormData.fromMap({
      'name': name,
      'categoryId': ?categoryId,
      if (file != null) ...{'file': await _toMultipartFile(name, file), ..._resize},
    });

    return sendRequest(
      () => _dio.put('/images/$id', data: formData),
      (data) => ImageItem.fromJson(data as Map<String, dynamic>),
      fallback: 'Não foi possível atualizar a imagem.',
    );
  }

  Future<void> remove(int id) {
    return sendRequest(() => _dio.delete('/images/$id'), (_) {}, fallback: 'Não foi possível remover a imagem.');
  }

  /// Monta o arquivo do upload com o tipo MIME correto (ex.: `image/jpeg`).
  /// O `Content-Type` multipart (com o boundary) é definido pelo próprio Dio.
  static Future<MultipartFile> _toMultipartFile(String name, File file) async {
    final ext = file.path.split('.').last.toLowerCase();
    return MultipartFile.fromBytes(await file.readAsBytes(), filename: '$name.$ext', contentType: MediaType('image', imageSubtypeFor(ext)));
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
