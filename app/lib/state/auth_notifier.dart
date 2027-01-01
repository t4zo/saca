import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/user.dart';
import 'package:saca/data/repositories/auth_repository.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/session_storage.dart';

/// Usuário logado (`null` quando ninguém entrou).
///
/// Ao iniciar, restaura a sessão salva. O token de acesso é renovado com o
/// refresh token antes de vencer (e quando a API o recusa); a sessão só
/// termina quando a API recusa a renovação ou quando o refresh token vence.
/// Os métodos lançam `AppException` com a mensagem para o usuário em caso de
/// erro.
final authProvider = AsyncNotifierProvider<AuthNotifier, User?>(AuthNotifier.new, retry: (_, _) => null);

class AuthNotifier extends AsyncNotifier<User?> {
  /// Usada quando o token não informa a validade (`exp`).
  static const fallbackSessionDuration = Duration(hours: 24);

  /// Antecedência com que o token de acesso é renovado.
  static const refreshMargin = Duration(minutes: 1);

  /// Espera para tentar renovar de novo quando a API não respondeu.
  static const refreshRetryDelay = Duration(minutes: 1);

  /// Espera mínima para renovar um token recém-recebido. Sem ela, um token
  /// que já chega vencido (validade muito curta ou relógio do aparelho
  /// adiantado) faria o app renovar sem parar.
  static const minRefreshInterval = Duration(seconds: 30);

  Timer? _timer;
  Future<User?>? _refreshing;
  User? _user;

  /// Muda a cada sessão iniciada ou encerrada, para descartar a resposta de
  /// uma renovação que começou numa sessão que já acabou.
  int _generation = 0;

  AuthRepository get _repository => ref.read(authRepositoryProvider);
  SessionStorage get _storage => ref.read(sessionStorageProvider);

  @override
  Future<User?> build() async {
    ref.onDispose(() => _timer?.cancel());
    return _restoreSessionAsync();
  }

  /// Com [remember] a sessão dura 30 dias; sem ele, 12 horas.
  Future<void> signIn({required String email, required String password, bool remember = false}) async {
    final user = await _repository.signIn(email: email, password: password, remember: remember);
    await _startSessionAsync(user);
  }

  /// Cria a conta e já entra com ela (a API devolve a sessão no cadastro).
  Future<void> signUp({required String username, required String email, required String password, required String confirmPassword}) async {
    final user = await _repository.signUp(username: username, email: email, password: password, confirmPassword: confirmPassword);
    await _startSessionAsync(user);
  }

  /// Sai e apaga do aparelho a sessão e a cópia offline das imagens pessoais.
  /// A sessão também é encerrada na API, sem esperar a resposta (funciona
  /// mesmo sem internet).
  Future<void> signOut() async {
    final refreshToken = _user?.refreshToken;
    await _endSessionAsync();
    if (refreshToken != null) unawaited(_endRemoteSessionAsync(refreshToken));
  }

  /// Confere a senha de quem está logado (para trocar o PIN esquecido).
  Future<void> verifyPassword(String password) async {
    final user = _user;
    if (user == null) throw StateError('Ninguém entrou');
    final verified = await _repository.signIn(email: user.email, password: password);

    // O login só serviu para conferir a senha: encerra a sessão que ele abriu
    final refreshToken = verified.refreshToken;
    if (refreshToken != null) unawaited(_endRemoteSessionAsync(refreshToken));
  }

  /// Troca a senha. A API encerra todas as sessões e devolve uma nova, que
  /// passa a ser a deste aparelho.
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    final user = await _repository.changePassword(currentPassword: currentPassword, newPassword: newPassword, refreshToken: _user?.refreshToken);
    await _startSessionAsync(user);
  }

  /// Pede o código para criar uma senha nova ("Esqueci a senha").
  Future<void> requestPasswordReset(String email) => _repository.requestPasswordReset(email);

  /// Cria uma senha nova com o código recebido por e-mail e entra na conta.
  Future<void> resetPassword({required String email, required String code, required String newPassword, bool remember = false}) async {
    final user = await _repository.resetPassword(email: email, code: code, newPassword: newPassword, remember: remember);
    await _startSessionAsync(user);
  }

  /// Remove a conta e sai. Se a API recusar, continua logado.
  Future<void> removeAccount() async {
    await _repository.removeAccount();
    // A API apaga as sessões junto com a conta
    await _endSessionAsync();
  }

  /// Chamado pelo cliente HTTP quando a API recusa [rejectedToken] (401).
  /// Devolve um token válido para repetir a requisição, ou `null`.
  Future<String?> recoverFromUnauthorized(String rejectedToken) async {
    final user = _user;
    if (user == null) return null;
    // Outra requisição já renovou a sessão
    if (user.token != rejectedToken) return user.token;
    return (await refreshSession())?.token;
  }

  /// Renova o token de acesso. Chamadas simultâneas usam a mesma renovação.
  Future<User?> refreshSession() => _refreshing ??= _refreshAsync().whenComplete(() => _refreshing = null);

  Future<User?> _refreshAsync() async {
    final user = _user;
    if (user == null) return null;

    final refreshToken = user.refreshToken;
    if (refreshToken == null) {
      // Sessão salva antes do refresh token existir: não há como renovar
      await _endSessionAsync();
      return null;
    }

    final generation = _generation;
    try {
      final renewed = await _repository.refresh(refreshToken);
      if (generation != _generation) {
        // Saiu enquanto renovava: a sessão nova não deve ficar aberta na API
        final renewedRefreshToken = renewed.refreshToken;
        if (renewedRefreshToken != null) unawaited(_endRemoteSessionAsync(renewedRefreshToken));
        return null;
      }
      await _startSessionAsync(renewed, refreshed: true);
      return renewed;
    } on AppException catch (error) {
      if (generation != _generation) return null;
      if (error.statusCode == 400 || error.statusCode == 401) {
        // A API recusou: sessão vencida, revogada ou conta removida
        await _endSessionAsync();
      } else {
        // Sem internet ou servidor fora do ar: continua logado e tenta depois
        _scheduleRetry();
      }
      return null;
    }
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
      _generation++;
      _user = user;
      // Com o token de acesso já vencido, renova logo
      _schedule(user);
      return user;
    } catch (_) {
      // Sessão salva corrompida ou ilegível: começa deslogado.
      await _storage.deleteAsync();
      return null;
    }
  }

  /// [refreshed]: [user] veio de uma renovação (ver [minRefreshInterval]).
  Future<void> _startSessionAsync(User user, {bool refreshed = false}) async {
    _generation++;
    _user = user;
    _schedule(user, minDelay: refreshed ? minRefreshInterval : Duration.zero);
    state = AsyncData(user);
    await _storage.writeAsync(json.encode({'user': user.toJson(), 'expiryDate': sessionExpiryOf(user).toIso8601String()}));
  }

  Future<void> _endSessionAsync() async {
    _generation++;
    _timer?.cancel();
    _timer = null;
    final userId = _user?.id;
    _user = null;
    // Começa antes de trocar o usuário: a troca carrega a prancha de visitante, que
    // espera a limpeza terminar para guardar as imagens dela
    final clearing = userId == null ? null : ref.read(imageCacheServiceProvider).clearAsync();
    state = const AsyncData(null);
    await _storage.deleteAsync();
    if (userId != null) await ref.read(boardCacheProvider).deleteAsync(userId);
    await clearing;
  }

  Future<void> _endRemoteSessionAsync(String refreshToken) async {
    try {
      await _repository.signOut(refreshToken);
    } catch (_) {
      // Sem internet: a sessão vence sozinha na API
    }
  }

  /// Com refresh token, renova um pouco antes do token de acesso vencer;
  /// sem ele (sessão antiga), sai quando o token de acesso vence.
  void _schedule(User user, {Duration minDelay = Duration.zero}) {
    _timer?.cancel();
    final accessExpiry = accessExpiryOf(user);
    if (user.refreshToken == null) {
      _timer = Timer(_until(accessExpiry), () => unawaited(signOut()));
      return;
    }
    final delay = _until(accessExpiry.subtract(refreshMargin));
    _timer = Timer(delay < minDelay ? minDelay : delay, () => unawaited(refreshSession()));
  }

  void _scheduleRetry() {
    final user = _user;
    if (user == null) return;
    if (!sessionExpiryOf(user).isAfter(DateTime.now())) {
      unawaited(_endSessionAsync());
      return;
    }
    _timer?.cancel();
    _timer = Timer(refreshRetryDelay, () => unawaited(refreshSession()));
  }

  static Duration _until(DateTime date) {
    final duration = date.difference(DateTime.now());
    return duration.isNegative ? Duration.zero : duration;
  }

  static DateTime accessExpiryOf(User user) => expiryDateFromToken(user.token) ?? DateTime.now().add(fallbackSessionDuration);

  /// Fim da sessão: a validade do refresh token ou, sem ele, a do token de
  /// acesso.
  static DateTime sessionExpiryOf(User user) {
    if (user.refreshToken == null) return accessExpiryOf(user);
    return user.refreshTokenExpiresAt ?? DateTime.now().add(fallbackSessionDuration);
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
