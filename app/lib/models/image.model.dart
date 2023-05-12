class Image {
  late final int id;
  late final int categoryId;
  late final int? userId;
  late final String name;
  late final String url;
  late final String fullyQualifiedPublicUrl;

  Image({
    required this.id,
    required this.categoryId,
    required this.userId,
    required this.name,
    required this.url,
  });

  Image.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    categoryId = json['categoryId'];
    userId = json['userId'];
    name = json['name'];
    url = json['url'];
  }

  Map<String, dynamic> toJson() {
    final _data = <String, dynamic>{};
    _data['id'] = id;
    _data['categoryId'] = categoryId;
    _data['userId'] = userId;
    _data['name'] = name;
    _data['url'] = url;
    return _data;
  }

  @override
  String toString() {
    return this.name;
  }
}
