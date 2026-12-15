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

  test('a validade vem do exp do JWT e o logout é automático ao expirar', () async {
    fakes.auth.token = jwtWithExp(DateTime.now().subtract(const Duration(seconds: 1)));
    final auth = await ready();

    await auth.signIn(email: 'ana@exemplo.com', password: correctPassword);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(container.read(authProvider).value, isNull);
    expect(fakes.storage.value, isNull);
  });

  test('cadastro faz um único login', () async {
    final auth = await ready();
    await auth.signUp(username: 'ana', email: 'ana@exemplo.com', password: correctPassword, confirmPassword: correctPassword);

    expect(fakes.auth.signUpCalls, 1);
    expect(fakes.auth.signInCalls, 1);
    expect(container.read(authProvider).value, isNotNull);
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
