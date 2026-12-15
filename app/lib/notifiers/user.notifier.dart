import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/repositories/user.repository.dart';

class UserState {
  User? user;

  bool get isAuthenticated => user != null;

  UserState(this.user);

  UserState.empty() {
    this.user = null;
  }
}

class UserStateNotifier extends StateNotifier<UserState> {
  final UserRepository _userRepository;

  UserStateNotifier(this._userRepository) : super(UserState.empty());

  bool isAuthenticated() => state.isAuthenticated;
  User? user() => state.user;

  void setUser(User? user) {
    state = UserState(user);
  }

  /// Remove a conta do usuário logado. Retorna "" em caso de sucesso
  /// ou a mensagem de erro.
  Future<String> removeAsync() async {
    final http = await _userRepository.removeAsync(this.state.user!);
    if (http.error != null) return http.errorMessage!;

    state = UserState.empty();
    return "";
  }
}
