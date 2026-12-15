import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/account_page.dart';
import 'package:saca/ui/board/board_page.dart';
import 'package:saca/ui/home_shell.dart';

import 'fakes.dart';

Future<ProviderContainer> pumpPage(WidgetTester tester, Widget page, Fakes fakes) async {
  final container = ProviderContainer.test(overrides: fakes.overrides, retry: (_, _) => null);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('aba Conta em telas pequenas e na horizontal', () {
    for (final size in [const Size(320, 480), const Size(640, 360)]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpPage(tester, const AccountPage(), Fakes());
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Criar conta').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Confirmar Senha'), findsOneWidget);
      });

      testWidgets('logado em ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpPage(tester, const AccountPage(), Fakes()..storeSession());
        expect(tester.takeException(), isNull);
        expect(find.text('Remover conta'), findsOneWidget);
      });
    }
  });

  testWidgets('entrar pela aba Conta volta para a prancha', (tester) async {
    final fakes = Fakes();
    final container = await pumpPage(tester, const HomeShell(), fakes);

    await tester.tap(find.text('Conta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@exemplo.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), correctPassword);
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();

    expect(container.read(authProvider).value, isNotNull);
    final shell = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(shell.selectedIndex, 0);
  });

  testWidgets('senha errada mostra a mensagem e continua deslogado', (tester) async {
    final fakes = Fakes();
    final container = await pumpPage(tester, const AccountPage(), fakes);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@exemplo.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), 'errada');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Senha incorreta'), findsOneWidget);
    expect(container.read(authProvider).value, isNull);
  });

  testWidgets('logado, a aba Conta mostra o usuário, "Sair" e "Remover conta"', (tester) async {
    final fakes = Fakes()..storeSession();
    await pumpPage(tester, const AccountPage(), fakes);

    expect(find.text('Olá, ana'), findsOneWidget);
    expect(find.text('ana@exemplo.com'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);
    expect(find.text('Remover conta'), findsOneWidget);
  });

  testWidgets('prancha: erro com "Tentar novamente" e sem buscar de novo a cada rebuild', (tester) async {
    final fakes = Fakes();
    fakes.categories.fail = true;
    await pumpPage(tester, const BoardPage(), fakes);

    expect(find.text('Sem conexão com o servidor.'), findsOneWidget);
    expect(fakes.categories.calls, 1);

    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(fakes.categories.calls, 1);

    fakes.categories.fail = false;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();

    expect(fakes.categories.calls, 2);
    expect(find.text('água'), findsOneWidget);
  });

  testWidgets('botão de adicionar imagem aparece ao entrar e some ao sair', (tester) async {
    final fakes = Fakes();
    final container = await pumpPage(tester, const BoardPage(), fakes);
    expect(find.byType(FloatingActionButton), findsNothing);

    await container.read(authProvider.notifier).signIn(email: 'ana@exemplo.com', password: correctPassword);
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(fakes.categories.calls, 2, reason: 'recarrega as imagens ao entrar');

    await container.read(authProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('toque longo numa imagem pessoal abre editar/remover', (tester) async {
    final fakes = Fakes()..storeSession();
    await pumpPage(tester, const BoardPage(), fakes);

    await tester.longPress(find.text('água'));
    await tester.pumpAndSettle();

    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Remover'), findsOneWidget);
  });
}
