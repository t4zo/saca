import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/notifiers/user.notifier.dart';
import 'package:saca/repositories/user.repository.dart';
import 'package:saca/services/session.storage.dart';
import 'package:saca/view-models/signin.viewmodel.dart';
import 'package:saca/view-models/signup.viewmodel.dart';

class SessionState {
  final String? token;
  final DateTime? expiryDate;

  const SessionState({this.token, this.expiryDate});

  const SessionState.empty()
      : token = null,
        expiryDate = null;
}

class SessionStore extends StateNotifier<SessionState> {
  /// Usada quando o token não informa a validade (`exp`).
  static const fallbackSessionDuration = Duration(hours: 24);

  final UserStateNotifier _userStateNotifier;
  final UserRepository _userRepository;
  final SessionStorage _sessionStorage;
  Timer? _authTimer;

  SessionStore(this._userStateNotifier, this._userRepository, this._sessionStorage) : super(const SessionState.empty());

  Future<String> signInAsync(SignInViewModel signInViewModel) async {
    final http = await _userRepository.signInAsync(signInViewModel);
    if (http.error != null) return http.errorMessage!;

    await _startSessionAsync(http.response!);
    return "";
  }

  /// Cria a conta e já entra com ela.
  Future<String> signUpAsync(SignUpViewModel model) async {
    final http = await _userRepository.signUpAsync(model);
    if (http.error != null) return http.errorMessage!;

    return signInAsync(SignInViewModel(email: model.email, password: model.password, remember: false, busy: false));
  }

  Future<void> signOutAsync() async {
    _authTimer?.cancel();
    _authTimer = null;
    _userStateNotifier.setUser(null);
    state = const SessionState.empty();
    await _sessionStorage.deleteAsync();
  }

  Future<User?> tryAutoLoginAsync() async {
    try {
      final stored = await _sessionStorage.readAsync();
      if (stored == null) return null;

      final session = json.decode(stored) as Map<String, dynamic>;
      final expiryDate = DateTime.parse(session['expiryDate'] as String);
      if (!expiryDate.isAfter(DateTime.now())) {
        await _sessionStorage.deleteAsync();
        return null;
      }

      final user = User.fromJson(session['user'] as Map<String, dynamic>);
      _userStateNotifier.setUser(user);
      _scheduleAutoLogout(expiryDate);
      state = SessionState(token: user.token, expiryDate: expiryDate);
      return user;
    } catch (_) {
      // Sessão salva corrompida ou ilegível: começa deslogado.
      await _sessionStorage.deleteAsync();
      return null;
    }
  }

  Future<void> _startSessionAsync(User user) async {
    final expiryDate = expiryDateFromToken(user.token) ?? DateTime.now().add(fallbackSessionDuration);

    _userStateNotifier.setUser(user);
    _scheduleAutoLogout(expiryDate);
    state = SessionState(token: user.token, expiryDate: expiryDate);

    await _sessionStorage.writeAsync(json.encode({'user': user, 'expiryDate': expiryDate.toIso8601String()}));
  }

  void _scheduleAutoLogout(DateTime expiryDate) {
    _authTimer?.cancel();
    final timeToExpiry = expiryDate.difference(DateTime.now());
    _authTimer = Timer(timeToExpiry.isNegative ? Duration.zero : timeToExpiry, signOutAsync);
  }

  @override
  void dispose() {
    _authTimer?.cancel();
    super.dispose();
  }

  /// Lê a validade (`exp`) de um JWT, sem validar a assinatura.
  /// Retorna `null` se o token não for um JWT ou não tiver `exp`.
  static DateTime? expiryDateFromToken(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;

      final payload = json.decode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      final exp = payload is Map ? payload['exp'] : null;
      if (exp is! num) return null;

      return DateTime.fromMillisecondsSinceEpoch((exp * 1000).toInt());
    } catch (_) {
      return null;
    }
  }
}
