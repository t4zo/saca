class SignInViewModel {
  late String email;
  late String password;
  late bool remember;
  late bool busy;

  SignInViewModel({
    required this.email,
    required this.password,
    required this.remember,
    required this.busy,
  });

  SignInViewModel.empty() {
    email = '';
    password = '';
    remember = false;
    busy = false;
  }

  SignInViewModel.fromJson(Map<String, dynamic> json) {
    email = json['email'];
    password = json['password'];
    remember = json['remember'];
    busy = json['busy'];
  }

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{};
    data['email'] = email;
    data['password'] = password;
    data['remember'] = remember;
    data['busy'] = busy;
    return data;
  }
}
