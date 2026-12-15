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
    final data = <String, dynamic>{};
    data['username'] = username;
    data['email'] = email;
    data['password'] = password;
    data['confirmPassword'] = confirmPassword;
    data['roles'] = roles;
    return data;
  }
}
