import 'package:flutter/foundation.dart';
import 'package:saca/data/models/image_item.dart';

class Category {
  final int id;
  final String name;
  final List<ImageItem> images;

  const Category({required this.id, required this.name, required this.images});

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as int,
    name: json['name'] as String,
    images: List.unmodifiable((json['images'] as List).map((image) => ImageItem.fromJson(image as Map<String, dynamic>))),
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'images': images.map((image) => image.toJson()).toList()};

  @override
  bool operator ==(Object other) => other is Category && other.id == id && other.name == name && listEquals(other.images, images);

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(images));
}

extension CategoryListImages on List<Category> {
  /// Todas as imagens, na ordem das categorias.
  List<ImageItem> get allImages => expand((category) => category.images).toList();
}
