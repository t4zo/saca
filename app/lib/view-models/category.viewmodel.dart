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
    final data = <String, dynamic>{};
    data['id'] = id;
    data['name'] = name;
    data['images'] = images;
    data['isExpanded'] = isExpanded;
    return data;
  }

  CategoryViewModel.fromCategory(Category category) {
    id = category.id;
    name = category.name;
    images = category.images;
    isExpanded = false;
  }

  static Iterable<CategoryViewModel> fromCategoryList(List<Category> categories) {
    return categories.map((category) => CategoryViewModel.fromCategory(category));
  }
}
