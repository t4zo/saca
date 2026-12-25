import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/state/auth_notifier.dart';

import 'fakes.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
  });

  Future<AuthNotifier> ready() async {
    await container.read(authProvider.future);
    return container.read(authProvider.notifier);
  }

  test('entrar salva a sessão e sair apaga a sessão salva', () async {
    final auth = await ready();
    await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

    expect(container.read(authProvider).value?.email, 'ana@exemplo.com');
    expect(fakes.storage.value, isNotNull);

    await auth.signOut();

    expect(container.read(authProvider).value, isNull);
    expect(fakes.storage.value, isNull);
  });

  test('a senha vai sem trim e o erro chega como AppException', () async {
    final auth = await ready();

    await expectLater(auth.signIn(email: 'ana@exemplo.com', password: 'senha 123'), throwsA(isA<AppException>()));
    expect(container.read(authProvider).value, isNull);
  });

  test('reabrir o app com sessão válida restaura o usuário', () async {
    fakes.storeSession();
    expect((await container.read(authProvider.future))?.email, 'ana@exemplo.com');
  });

  test('sessão expirada ou corrompida é descartada', () async {
    fakes.storeSession(expiryDate: DateTime.now().subtract(const Duration(minutes: 1)));
    expect(await container.read(authProvider.future), isNull);
    expect(fakes.storage.value, isNull);

    final other = ProviderContainer.test(overrides: (Fakes()..storage.value = '{quebrado').overrides);
    expect(await other.read(authProvider.future), isNull);
  });

  test('sessão sem refresh token (API antiga): sai quando o token de acesso vence', () async {
    fakes.auth.token = jwtWithExp(DateTime.now().subtract(const Duration(seconds: 1)));
    final auth = await ready();

    await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(container.read(authProvider).value, isNull);
    expect(fakes.storage.value, isNull);
  });

  test('cadastro usa a sessão devolvida pela API, sem login extra', () async {
    final auth = await ready();
    await auth.signUp(username: 'ana', email: 'ana@exemplo.com', password: correctPassword, confirmPassword: correctPassword);

    expect(fakes.auth.signUpCalls, 1);
    expect(fakes.auth.signInCalls, 0);
    expect(container.read(authProvider).value, isNotNull);
    expect(fakes.storage.value, isNotNull);
  });

  group('refresh token', () {
    setUp(() {
      fakes.auth
        ..refreshToken = 'refresh-1'
        ..refreshTokenExpiresAt = DateTime.now().add(const Duration(hours: 12));
    });

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

    test('sair encerra a sessão também na API', () async {
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

      await auth.signOut();
      await settle();

      expect(container.read(authProvider).value, isNull);
      expect(fakes.auth.signOutTokens, ['refresh-1']);
    });

    test('sair sem internet sai do mesmo jeito', () async {
      fakes.auth.failSignOut = true;
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

      await auth.signOut();
      await settle();

      expect(container.read(authProvider).value, isNull);
      expect(fakes.storage.value, isNull);
    });

    test('conferir a senha encerra a sessão aberta só para conferir', () async {
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);
      fakes.auth.refreshToken = 'refresh-da-conferencia';

      await auth.verifyPassword(correctPassword);
      await settle();

      expect(fakes.auth.signOutTokens, ['refresh-da-conferencia']);
      expect(container.read(authProvider).value?.refreshToken, 'refresh-1');
    });

    test('a sessão salva vale até o refresh token vencer, não o token de acesso', () async {
      fakes.auth.token = jwtWithExp(DateTime.now().add(const Duration(minutes: 30)));
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

      final saved = jsonDecode(fakes.storage.value!) as Map<String, dynamic>;
      expect(DateTime.parse(saved['expiryDate'] as String), fakes.auth.refreshTokenExpiresAt);
      expect((saved['user'] as Map)['refreshToken'], 'refresh-1');
    });

    test('renova o token de acesso antes de vencer e salva a sessão nova', () async {
      // Vence dentro da margem de renovação: renova na hora
      fakes.auth.token = jwtWithExp(DateTime.now().add(const Duration(seconds: 30)));
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);
      await settle();

      expect(fakes.auth.refreshCalls, ['refresh-1']);
      expect(container.read(authProvider).value?.token, 'token-renovado');
      expect(container.read(authProvider).value?.refreshToken, 'renovado-1');
      expect(fakes.storage.value, contains('renovado-1'));
    });

    test('reabrir o app com o token de acesso vencido renova a sessão', () async {
      fakes.auth.token = jwtWithExp(DateTime.now().subtract(const Duration(hours: 1)));
      fakes.storeSession(expiryDate: fakes.auth.refreshTokenExpiresAt);

      expect((await container.read(authProvider.future))?.email, 'ana@exemplo.com');
      await settle();

      expect(fakes.auth.refreshCalls, ['refresh-1']);
      expect(container.read(authProvider).value?.token, 'token-renovado');
    });

    test('a API recusar a renovação encerra a sessão', () async {
      fakes.auth.refreshError = const AppException('Token inválido', statusCode: 401);
      fakes.auth.token = jwtWithExp(DateTime.now().subtract(const Duration(hours: 1)));
      fakes.storeSession(expiryDate: fakes.auth.refreshTokenExpiresAt);

      await container.read(authProvider.future);
      await settle();

      expect(container.read(authProvider).value, isNull);
      expect(fakes.storage.value, isNull);
      expect(fakes.imageCache.clears, 1);
    });

    test('sem internet na renovação, continua logado (offline)', () async {
      fakes.auth.refreshError = const AppException('Sem conexão com o servidor.');
      fakes.auth.token = jwtWithExp(DateTime.now().subtract(const Duration(hours: 1)));
      fakes.storeSession(expiryDate: fakes.auth.refreshTokenExpiresAt);

      await container.read(authProvider.future);
      await settle();

      expect(fakes.auth.refreshCalls, hasLength(1));
      expect(container.read(authProvider).value, isNotNull);
      expect(fakes.storage.value, isNotNull);
    });

    test('401 em várias requisições ao mesmo tempo faz uma única renovação', () async {
      fakes.auth.token = jwtWithExp(DateTime.now().add(const Duration(hours: 1)));
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);
      final rejected = fakes.auth.token;

      final tokens = await Future.wait([auth.recoverFromUnauthorized(rejected), auth.recoverFromUnauthorized(rejected)]);
      expect(tokens, ['token-renovado', 'token-renovado']);
      expect(fakes.auth.refreshCalls, hasLength(1));

      // Uma requisição atrasada com o token antigo usa o que já foi renovado
      expect(await auth.recoverFromUnauthorized(rejected), 'token-renovado');
      expect(fakes.auth.refreshCalls, hasLength(1));
    });

    test('token que já chega vencido não faz renovar sem parar', () async {
      // Relógio do aparelho adiantado: todo token parece vencido
      fakes.auth.token = jwtWithExp(DateTime.now().subtract(const Duration(hours: 1)));
      fakes.auth.renewedToken = jwtWithExp(DateTime.now().subtract(const Duration(hours: 1)));
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(fakes.auth.refreshCalls, hasLength(1));
      expect(container.read(authProvider).value, isNotNull);
    });

    test('sair durante uma renovação descarta a sessão renovada', () async {
      fakes.auth.token = jwtWithExp(DateTime.now().add(const Duration(hours: 1)));
      final auth = await ready();
      await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

      final refreshing = auth.refreshSession();
      await auth.signOut();
      expect(await refreshing, isNull);
      await settle();

      expect(container.read(authProvider).value, isNull);
      expect(fakes.storage.value, isNull);
      expect(fakes.auth.signOutTokens, containsAll(['refresh-1', 'renovado-1']));
    });
  });

  test('trocar a senha passa a usar e a salvar a sessão nova', () async {
    fakes.auth.refreshToken = 'refresh-1';
    final auth = await ready();
    await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

    await auth.changePassword(currentPassword: correctPassword, newPassword: ' nova 1 ');

    // As senhas vão sem trim, com o refresh token da sessão atual
    expect(fakes.auth.passwordCalls, ['trocar:$correctPassword: nova 1 :refresh-1']);
    expect(container.read(authProvider).value?.token, 'token-da-senha-nova');
    expect(fakes.storage.value, contains('refresh-da-senha-nova'));
  });

  test('se a API recusar a troca de senha, a sessão atual continua', () async {
    fakes.auth
      ..refreshToken = 'refresh-1'
      ..passwordError = const AppException('Senha atual incorreta', statusCode: 400);
    final auth = await ready();
    await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

    await expectLater(auth.changePassword(currentPassword: 'errada', newPassword: 'nova1234'), throwsA(isA<AppException>()));

    expect(container.read(authProvider).value?.refreshToken, 'refresh-1');
    expect(fakes.storage.value, contains('refresh-1'));
  });

  test('criar a senha nova com o código já entra na conta', () async {
    final auth = await ready();

    await auth.requestPasswordReset('ana@exemplo.com');
    expect(container.read(authProvider).value, isNull);
    await auth.resetPassword(email: 'ana@exemplo.com', code: 'ABCD-2345', newPassword: 'nova1234', remember: true);

    expect(fakes.auth.passwordCalls, ['pedir:ana@exemplo.com', 'criar:ana@exemplo.com:ABCD-2345:nova1234:true']);
    expect(container.read(authProvider).value?.email, 'ana@exemplo.com');
    expect(fakes.storage.value, contains('refresh-da-senha-nova'));
  });

  test('remover a conta só sai depois que a API confirma', () async {
    final auth = await ready();
    await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);

    fakes.auth.failRemoval = true;
    await expectLater(auth.removeAccount(), throwsA(isA<AppException>()));
    expect(container.read(authProvider).value, isNotNull);

    fakes.auth.failRemoval = false;
    await auth.removeAccount();
    expect(container.read(authProvider).value, isNull);
    expect(fakes.storage.value, isNull);
  });

  group('expiryDateFromToken', () {
    test('lê o exp de um JWT', () {
      final exp = DateTime.fromMillisecondsSinceEpoch(1900000000 * 1000);
      expect(AuthNotifier.expiryDateFromToken(jwtWithExp(exp)), exp);
    });

    test('retorna null para tokens que não são JWT', () {
      expect(AuthNotifier.expiryDateFromToken('abc'), isNull);
      expect(AuthNotifier.expiryDateFromToken('a.b.c'), isNull);
      expect(AuthNotifier.expiryDateFromToken(''), isNull);
    });
  });
}
