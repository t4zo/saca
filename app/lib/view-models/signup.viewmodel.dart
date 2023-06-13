class SignUpViewModel {
  late String username;
  late String email;
  late String password;
  late String confirmPassword;
  late List<String> roles;

  SignUpViewModel({
    required this.username,
    required this.email,
    required this.password,
    required this.confirmPassword,
    required this.roles,
  });

  SignUpViewModel.empty() {
    username = '';
    email = '';
    password = '';
    confirmPassword = '';
    roles = [];
  }

  SignUpViewModel.fromJson(Map<String, dynamic> json) {
    username = json['username'];
    email = json['email'];
    password = json['password'];
    confirmPassword = json['confirmPassword'];
    roles = List.castFrom<dynamic, String>(json['roles']);
  }

  Map<String, dynamic> toJson() {
    final _data = <String, dynamic>{};
    _data['username'] = username;
    _data['email'] = email;
    _data['password'] = password;
    _data['confirmPassword'] = confirmPassword;
    _data['roles'] = roles;
    return _data;
  }
}
