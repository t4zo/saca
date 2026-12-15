import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saca/http_response.dart';
import 'package:saca/models/category.model.dart';
import 'package:saca/models/image.model.dart' as Images;
import 'package:saca/models/user.model.dart';
import 'package:saca/notifiers/category.notifier.dart';
import 'package:saca/notifiers/session.notifier.dart';
import 'package:saca/notifiers/user.notifier.dart';
import 'package:saca/providers.dart';
import 'package:saca/repositories/category.repository.dart';
import 'package:saca/repositories/image.repository.dart';
import 'package:saca/repositories/user.repository.dart';
import 'package:saca/views/images.view.dart';
import 'package:saca/views/signin.view.dart';
import 'package:saca/views/signup.view.dart';

const apiUrl = 'https://api.teste';

class FakeCategoryRepository extends CategoryRepository {
  int calls = 0;
  bool fail = true;

  FakeCategoryRepository() : super(baseUrl: apiUrl);

  @override
  Future<HttpResponse<List<Category>>> getAllAsync(User? user) async {
    calls++;
    if (fail) return HttpResponse(error: 'offline', errorMessage: 'Sem conexão com o servidor.');
    return HttpResponse(response: [
      Category(id: 1, name: 'Pessoal', images: [
        Images.Image(id: 1, categoryId: 1, userId: 1, name: 'água', url: 'https://imagens.teste/agua.png'),
      ]),
    ]);
  }
}

User fakeUser() => User(id: 1, username: 'ana', email: 'ana@exemplo.com', roles: ['User'], token: 't');

Future<ProviderContainer> pumpView(WidgetTester tester, Widget view, {FakeCategoryRepository? categories}) async {
  final container = ProviderContainer(overrides: [
    userProvider.overrideWith((ref) => UserStateNotifier(UserRepository(baseUrl: apiUrl))),
    sessionProvider.overrideWith(
      (ref) => SessionStore(ref.read(userProvider.notifier), UserRepository(baseUrl: apiUrl), ref.read(sessionStorageProvider)),
    ),
    if (categories != null)
      categoryProvider.overrideWith(
        (ref) => CategoryStateNotifier(ref.read(userProvider.notifier), categories, ImageRepository(baseUrl: apiUrl)),
      ),
  ]);
  addTearDown(container.dispose);

  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(home: view)));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('telas de conta em telas pequenas e na horizontal (B12)', () {
    for (final size in [const Size(320, 480), const Size(640, 360)]) {
      testWidgets('login em ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpView(tester, SignInView());

        expect(tester.takeException(), isNull);
        expect(find.text('Entrar'), findsOneWidget);
      });

      testWidgets('cadastro em ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpView(tester, SignUpView());

        expect(tester.takeException(), isNull);
        expect(find.text('Registrar'), findsOneWidget);
      });
    }
  });

  testWidgets('logado, o login mostra o email e o botão "Remover conta"', (tester) async {
    final container = await pumpView(tester, SignInView());

    container.read(userProvider.notifier).setUser(fakeUser());
    await tester.pumpAndSettle();

    expect(find.text('ana@exemplo.com'), findsOneWidget);
    expect(find.text('Remover conta'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);
    expect(find.text('Esqueceu a senha?'), findsNothing);
  });

  testWidgets('imagens: erro com "Tentar novamente" e sem buscar de novo a cada rebuild (B6)', (tester) async {
    final categories = FakeCategoryRepository();
    await pumpView(tester, ImagesView(), categories: categories);

    expect(find.text('Sem conexão com o servidor.'), findsOneWidget);
    expect(categories.calls, 1);

    // Rebuild por mudança de MediaQuery (ex.: teclado, rotação) não pode refazer a busca.
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(categories.calls, 1);

    categories.fail = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(categories.calls, 2);
    expect(find.text('água'), findsOneWidget);
  });

  testWidgets('botão de adicionar imagem aparece ao entrar e some ao sair (B7)', (tester) async {
    final categories = FakeCategoryRepository()..fail = false;
    final container = await pumpView(tester, ImagesView(), categories: categories);

    expect(find.byType(FloatingActionButton), findsNothing);

    container.read(userProvider.notifier).setUser(fakeUser());
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(categories.calls, 2, reason: 'recarrega as imagens ao entrar');

    container.read(userProvider.notifier).setUser(null);
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
  });
}
