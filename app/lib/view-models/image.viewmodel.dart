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
    final data = <String, dynamic>{};
    data['name'] = name;
    data['file'] = file;
    data['id'] = id;
    data['categoryId'] = categoryId;
    return data;
  }
}
