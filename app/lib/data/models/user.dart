import 'package:flutter/foundation.dart';

class User {
  final int id;
  final String username;
  final String email;
  final List<String> roles;
  final String token;

  const User({required this.id, required this.username, required this.email, required this.roles, required this.token});

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as int,
    username: json['username'] as String,
    email: json['email'] as String,
    roles: List.unmodifiable((json['roles'] as List? ?? const []).cast<String>()),
    token: json['token'] as String,
  );

  Map<String, dynamic> toJson() => {'id': id, 'username': username, 'email': email, 'roles': roles, 'token': token};

  @override
  bool operator ==(Object other) =>
      other is User && other.id == id && other.username == username && other.email == email && listEquals(other.roles, roles) && other.token == token;

  @override
  int get hashCode => Object.hash(id, username, email, Object.hashAll(roles), token);
}
