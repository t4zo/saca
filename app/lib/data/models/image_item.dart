/// Uma imagem da prancha.
class ImageItem {
  /// Categoria "Pessoal": a única em que o usuário pode criar, editar e
  /// remover imagens. Idealmente a API informaria isso (ex.: `canEdit`).
  static const personalCategoryId = 1;

  final int id;
  final int categoryId;
  final int? userId;
  final String name;
  final String url;

  const ImageItem({required this.id, required this.categoryId, required this.userId, required this.name, required this.url});

  bool get isEditable => categoryId == personalCategoryId;

  factory ImageItem.fromJson(Map<String, dynamic> json) => ImageItem(
    id: json['id'] as int,
    categoryId: json['categoryId'] as int,
    userId: json['userId'] as int?,
    name: json['name'] as String,
    url: json['url'] as String,
  );

  Map<String, dynamic> toJson() => {'id': id, 'categoryId': categoryId, 'userId': userId, 'name': name, 'url': url};

  @override
  bool operator ==(Object other) =>
      other is ImageItem && other.id == id && other.categoryId == categoryId && other.userId == userId && other.name == name && other.url == url;

  @override
  int get hashCode => Object.hash(id, categoryId, userId, name, url);

  @override
  String toString() => name;
}
