import 'dart:io';

class ImageViewModel {
  late String? name;
  late File? file;
  late int id;
  late int categoryId;

  ImageViewModel({
    required this.name,
    required this.file,
    required this.id,
    required this.categoryId,
  });

  ImageViewModel.fromJson(Map<String, dynamic> json) {
    name = json['name'];
    file = json['file'];
    id = json['id'];
    categoryId = json['categoryId'];
  }

  Map<String, dynamic> toJson() {
    final _data = <String, dynamic>{};
    _data['name'] = name;
    _data['file'] = file;
    _data['id'] = id;
    _data['categoryId'] = categoryId;
    return _data;
  }
}
