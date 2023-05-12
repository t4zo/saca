import 'package:saca/models/image.model.dart';

class Category {
  late final String name;
  late final List<Image> images;
  late final int id;

  Category({
    required this.name,
    required this.images,
    required this.id,
  });

  Category.fromJson(Map<String, dynamic> json) {
    name = json['name'];
    images = List.from(json['images']).map((e) => Image.fromJson(e)).toList();
    id = json['id'];
  }

  Map<String, dynamic> toJson() {
    final _data = <String, dynamic>{};
    _data['name'] = name;
    _data['images'] = images.map((e) => e.toJson()).toList();
    _data['id'] = id;
    return _data;
  }
}
