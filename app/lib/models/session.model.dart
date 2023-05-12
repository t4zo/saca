import 'dart:async';

class Session {
  late final int id;
  late final String token;
  late final DateTime expiryDate;
  late final Timer authTimer;

  Session({
    required this.id,
    required this.token,
    required this.expiryDate,
    required this.authTimer,
  });

  Session.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    token = json['token'];
    expiryDate = json['expiryDate'];
    authTimer = json['authTimer'];
  }

  Map<String, dynamic> toJson() {
    final _data = <String, dynamic>{};
    _data['id'] = id;
    _data['token'] = token;
    _data['expiryDate'] = expiryDate;
    _data['authTimer'] = authTimer;
    return _data;
  }
}
