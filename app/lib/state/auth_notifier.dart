import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/data/models/user.dart';
import 'package:saca/data/repositories/auth_repository.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/session_storage.dart';

/// Usuário logado (`null` quando ninguém entrou).
///
/// Ao iniciar, restaura a sessão salva. Os métodos lançam `AppException`
/// com a mensagem para o usuário em caso de erro.
final authProvider = AsyncNotifierProvider<AuthNotifier, User?>(AuthNotifier.new, retry: (_, _) => null);

class AuthNotifier extends AsyncNotifier<User?> {
  /// Usada quando o token não informa a validade (`exp`).
  static const fallbackSessionDuration = Duration(hours: 24);

  Timer? _expiryTimer;

  AuthRepository get _repository => ref.read(authRepositoryProvider);
  SessionStorage get _storage => ref.read(sessionStorageProvider);

  @override
  Future<User?> build() async {
    ref.onDispose(() => _expiryTimer?.cancel());
    return _restoreSessionAsync();
  }

  Future<void> signIn({required String email, required String password}) async {
    final user = await _repository.signIn(email: email, password: password);
    await _startSessionAsync(user);
  }

  /// Cria a conta e já entra com ela.
  Future<void> signUp({required String username, required String email, required String password, required String confirmPassword}) async {
    await _repository.signUp(username: username, email: email, password: password, confirmPassword: confirmPassword);
    await signIn(email: email, password: password);
  }

  /// Sai e apaga do aparelho a sessão e a cópia offline das imagens pessoais.
  Future<void> signOut() async {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final userId = state.value?.id;
    state = const AsyncData(null);
    await _storage.deleteAsync();
    if (userId != null) {
      await ref.read(boardCacheProvider).deleteAsync(userId);
      await ref.read(imageCacheServiceProvider).clearAsync();
    }
  }

  /// Confere a senha de quem está logado (para trocar o PIN esquecido).
  Future<void> verifyPassword(String password) async {
    final user = state.value;
    if (user == null) throw StateError('Ninguém entrou');
    await _repository.signIn(email: user.email, password: password);
  }

  /// Remove a conta e sai. Se a API recusar, continua logado.
  Future<void> removeAccount() async {
    await _repository.removeAccount();
    await signOut();
  }

  Future<User?> _restoreSessionAsync() async {
    try {
      final stored = await _storage.readAsync();
      if (stored == null) return null;

      final session = json.decode(stored) as Map<String, dynamic>;
      final expiryDate = DateTime.parse(session['expiryDate'] as String);
      if (!expiryDate.isAfter(DateTime.now())) {
        await _storage.deleteAsync();
        return null;
      }

      final user = User.fromJson(session['user'] as Map<String, dynamic>);
      _scheduleExpiry(expiryDate);
      return user;
    } catch (_) {
      // Sessão salva corrompida ou ilegível: começa deslogado.
      await _storage.deleteAsync();
      return null;
    }
  }

  Future<void> _startSessionAsync(User user) async {
    final expiryDate = expiryDateFromToken(user.token) ?? DateTime.now().add(fallbackSessionDuration);
    _scheduleExpiry(expiryDate);
    state = AsyncData(user);
    await _storage.writeAsync(json.encode({'user': user.toJson(), 'expiryDate': expiryDate.toIso8601String()}));
  }

  void _scheduleExpiry(DateTime expiryDate) {
    _expiryTimer?.cancel();
    final timeToExpiry = expiryDate.difference(DateTime.now());
    _expiryTimer = Timer(timeToExpiry.isNegative ? Duration.zero : timeToExpiry, signOut);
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
