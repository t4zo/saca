class User {
  late final int id;
  late final String username;
  late final String email;
  late final List<String> roles;
  late final String token;

  User({
    required this.id,
    required this.username,
    required this.email,
    required this.roles,
    required this.token,
  });

  User.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    username = json['username'];
    email = json['email'];
    roles = List.castFrom<dynamic, String>(json['roles']);
    token = json['token'];
  }

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['id'] = id;
    data['username'] = username;
    data['email'] = email;
    data['roles'] = roles;
    data['token'] = token;
    return data;
  }
}
