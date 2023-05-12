import 'dart:io';

class ImageViewModel {
  int? id;
  int? categoryId;
  String? name;
  File? file;

  ImageViewModel({this.id, this.name, this.categoryId, this.file});

  ImageViewModel.empty() {
    this.id = 0;
    this.categoryId = 0;
    this.name = '';
    this.file = new File('');
  }

  ImageViewModel.fromJson(Map<String, dynamic> json) {
    this.id = json['id'];
    this.categoryId = json['categoryId'];
    this.name = json['name'];
    this.file = json['file'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = new Map<String, dynamic>();
    data['id'] = this.id;
    data['name'] = this.name;
    data['categoryId'] = this.categoryId;
    data['file'] = this.file;
    return data;
  }
}
