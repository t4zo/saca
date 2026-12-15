import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:saca/http_response.dart';
import 'package:saca/models/user.model.dart';
import 'package:saca/notifiers/session.notifier.dart';
import 'package:saca/notifiers/user.notifier.dart';
import 'package:saca/repositories/user.repository.dart';
import 'package:saca/services/session.storage.dart';
import 'package:saca/view-models/signin.viewmodel.dart';
import 'package:saca/view-models/signup.viewmodel.dart';

class FakeSessionStorage extends SessionStorage {
  String? value;

  @override
  Future<String?> readAsync() async => value;

  @override
  Future<void> writeAsync(String value) async => this.value = value;

  @override
  Future<void> deleteAsync() async => value = null;
}

class FakeUserRepository extends UserRepository {
  final String token;
  int signInCalls = 0;
  int signUpCalls = 0;

  FakeUserRepository({this.token = 'token-sem-exp'}) : super(baseUrl: 'https://api.teste');

  User get user => User(id: 1, username: 'ana', email: 'ana@exemplo.com', roles: ['User'], token: token);

  @override
  Future<HttpResponse<User>> signInAsync(SignInViewModel model) async {
    signInCalls++;
    if (model.password != 'senha 123 ') return HttpResponse(error: 'HTTP 400', errorMessage: 'Senha incorreta');
    return HttpResponse(response: user);
  }

  @override
  Future<HttpResponse<User>> signUpAsync(SignUpViewModel model) async {
    signUpCalls++;
    return HttpResponse(response: user);
  }
}

String jwtWithExp(DateTime exp) {
  String part(Map<String, dynamic> json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'exp': exp.millisecondsSinceEpoch ~/ 1000})}.assinatura';
}

void main() {
  late FakeSessionStorage storage;
  late FakeUserRepository repository;
  late UserStateNotifier userNotifier;
  late SessionStore session;

  SignInViewModel credentials([String password = 'senha 123 ']) =>
      SignInViewModel(email: 'ana@exemplo.com', password: password, remember: false, busy: false);

  setUp(() {
    storage = FakeSessionStorage();
    repository = FakeUserRepository();
    userNotifier = UserStateNotifier(repository);
    session = SessionStore(userNotifier, repository, storage);
  });

  tearDown(() => session.dispose());

  test('entrar salva a sessão e sair apaga a sessão salva (B1)', () async {
    expect(await session.signInAsync(credentials()), '');
    expect(userNotifier.isAuthenticated(), isTrue);
    expect(storage.value, isNotNull);

    await session.signOutAsync();

    expect(userNotifier.isAuthenticated(), isFalse);
    expect(storage.value, isNull);

    // Reabrir o app depois de sair não deve logar de novo.
    final reopened = SessionStore(UserStateNotifier(repository), repository, storage);
    expect(await reopened.tryAutoLoginAsync(), isNull);
    reopened.dispose();
  });

  test('a senha é enviada sem trim (S6)', () async {
    expect(await session.signInAsync(credentials('senha 123 ')), '');
    expect(await session.signInAsync(credentials('senha 123')), 'Senha incorreta');
  });

  test('reabrir o app com sessão válida loga automaticamente', () async {
    await session.signInAsync(credentials());

    final reopenedUser = UserStateNotifier(repository);
    final reopened = SessionStore(reopenedUser, repository, storage);
    final user = await reopened.tryAutoLoginAsync();

    expect(user?.email, 'ana@exemplo.com');
    expect(reopenedUser.isAuthenticated(), isTrue);
    reopened.dispose();
  });

  test('sessão expirada é descartada', () async {
    storage.value = jsonEncode({
      'user': repository.user.toJson(),
      'expiryDate': DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String(),
    });

    expect(await session.tryAutoLoginAsync(), isNull);
    expect(storage.value, isNull);
  });

  test('sessão salva corrompida não trava o app', () async {
    storage.value = '{isso não é json';

    expect(await session.tryAutoLoginAsync(), isNull);
    expect(storage.value, isNull);
  });

  test('a validade vem do exp do JWT (B2)', () async {
    final exp = DateTime.now().add(const Duration(hours: 2));
    repository = FakeUserRepository(token: jwtWithExp(exp));
    session = SessionStore(UserStateNotifier(repository), repository, storage);

    await session.signInAsync(credentials());

    expect(session.state.expiryDate!.difference(exp).inSeconds.abs(), lessThanOrEqualTo(1));
  });

  test('sem exp no token, a validade é de 24 horas', () async {
    await session.signInAsync(credentials());

    final expected = DateTime.now().add(SessionStore.fallbackSessionDuration);
    expect(session.state.expiryDate!.difference(expected).inSeconds.abs(), lessThanOrEqualTo(5));
  });

  test('token expirado faz logout automático (B2)', () async {
    repository = FakeUserRepository(token: jwtWithExp(DateTime.now().subtract(const Duration(seconds: 1))));
    userNotifier = UserStateNotifier(repository);
    session = SessionStore(userNotifier, repository, storage);

    await session.signInAsync(credentials());
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(userNotifier.isAuthenticated(), isFalse);
    expect(storage.value, isNull);
  });

  test('cadastro faz um único login (B10)', () async {
    final model = SignUpViewModel(
      username: 'ana',
      email: 'ana@exemplo.com',
      password: 'senha 123 ',
      confirmPassword: 'senha 123 ',
      roles: [],
    );

    expect(await session.signUpAsync(model), '');
    expect(repository.signUpCalls, 1);
    expect(repository.signInCalls, 1);
    expect(userNotifier.isAuthenticated(), isTrue);
  });

  group('expiryDateFromToken', () {
    test('lê o exp de um JWT', () {
      final exp = DateTime.fromMillisecondsSinceEpoch(1900000000 * 1000);
      expect(SessionStore.expiryDateFromToken(jwtWithExp(exp)), exp);
    });

    test('retorna null para tokens que não são JWT', () {
      expect(SessionStore.expiryDateFromToken('abc'), isNull);
      expect(SessionStore.expiryDateFromToken('a.b.c'), isNull);
      expect(SessionStore.expiryDateFromToken(''), isNull);
    });
  });
}
