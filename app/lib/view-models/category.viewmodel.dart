import 'package:saca/models/category.model.dart';
import 'package:saca/models/image.model.dart';

class CategoryViewModel {
  late int id;
  late String name;
  late List<Image> images;
  late bool isExpanded;

  CategoryViewModel({
    required this.id,
    required this.name,
    required this.images,
    required this.isExpanded,
  });

  CategoryViewModel.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    name = json['name'];
    images = List.castFrom<dynamic, Image>(json['images']);
    isExpanded = json['isExpanded'];
  }

  Map<String, dynamic> toJson() {
    final _data = <String, dynamic>{};
    _data['id'] = id;
    _data['name'] = name;
    _data['images'] = images;
    _data['isExpanded'] = isExpanded;
    return _data;
  }

  CategoryViewModel.fromCategory(Category category) {
    this.id = category.id;
    this.name = category.name;
    this.images = category.images;
    this.isExpanded = false;
  }

  static Iterable<CategoryViewModel> fromCategoryList(List<Category> categories) {
    return categories.map((category) => CategoryViewModel.fromCategory(category));
  }
}
