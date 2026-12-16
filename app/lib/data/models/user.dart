import 'package:flutter/foundation.dart';

class User {
  final int id;
  final String username;
  final String email;
  final List<String> roles;

  /// Token de acesso (JWT), enviado em cada requisição.
  final String token;

  /// Troca por um novo par de tokens em `/auth/refresh`. `null` em sessões
  /// salvas por versões do app (ou da API) anteriores ao refresh.
  final String? refreshToken;

  /// Até quando o [refreshToken] vale: o fim da sessão.
  final DateTime? refreshTokenExpiresAt;

  const User({
    required this.id,
    required this.username,
    required this.email,
    required this.roles,
    required this.token,
    this.refreshToken,
    this.refreshTokenExpiresAt,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as int,
    username: json['username'] as String,
    email: json['email'] as String,
    roles: List.unmodifiable((json['roles'] as List? ?? const []).cast<String>()),
    token: json['token'] as String,
    refreshToken: json['refreshToken'] as String?,
    refreshTokenExpiresAt: json['refreshTokenExpiresAt'] == null ? null : DateTime.parse(json['refreshTokenExpiresAt'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'email': email,
    'roles': roles,
    'token': token,
    if (refreshToken != null) 'refreshToken': refreshToken,
    if (refreshTokenExpiresAt != null) 'refreshTokenExpiresAt': refreshTokenExpiresAt!.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      other is User &&
      other.id == id &&
      other.username == username &&
      other.email == email &&
      listEquals(other.roles, roles) &&
      other.token == token &&
      other.refreshToken == refreshToken &&
      other.refreshTokenExpiresAt == refreshTokenExpiresAt;

  @override
  int get hashCode => Object.hash(id, username, email, Object.hashAll(roles), token, refreshToken, refreshTokenExpiresAt);
}
