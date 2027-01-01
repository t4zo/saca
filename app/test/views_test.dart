import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/core/app_exception.dart';
import 'package:saca/data/models/app_settings.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/account/account_page.dart';
import 'package:saca/ui/account/form_fields.dart';
import 'package:saca/ui/app.dart';
import 'package:saca/ui/board/board_page.dart';
import 'package:saca/ui/board/image_form_sheet.dart';
import 'package:saca/ui/home_shell.dart';
import 'package:saca/ui/settings/settings_page.dart';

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

  group('"Lembrar de mim" no login', () {
    Future<void> signIn(WidgetTester tester) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@exemplo.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), correctPassword);
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();
    }

    testWidgets('vem marcado e pede a sessão de 30 dias', (tester) async {
      final fakes = Fakes();
      await pumpPage(tester, const AccountPage(), fakes);

      expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Lembrar de mim')).value, isTrue);
      await signIn(tester);

      expect(fakes.auth.signInRemember, [true]);
    });

    testWidgets('desmarcado pede a sessão curta', (tester) async {
      final fakes = Fakes();
      await pumpPage(tester, const AccountPage(), fakes);

      await tester.tap(find.text('Lembrar de mim'));
      await tester.pump();
      expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Lembrar de mim')).value, isFalse);
      await signIn(tester);

      expect(fakes.auth.signInRemember, [false]);
    });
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

  group('trocar a senha', () {
    Future<(Fakes, ProviderContainer)> openPage(WidgetTester tester) async {
      final fakes = Fakes()..auth.refreshToken = 'refresh-1';
      fakes.storeSession();
      final container = await pumpPage(tester, const AccountPage(), fakes);
      await tester.ensureVisible(find.text('Trocar senha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trocar senha'));
      await tester.pumpAndSettle();
      return (fakes, container);
    }

    Future<void> submit(WidgetTester tester, {required String current, required String next, String? confirmation}) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Senha atual'), current);
      await tester.enterText(find.widgetWithText(TextFormField, 'Senha nova'), next);
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar senha nova'), confirmation ?? next);
      await tester.tap(find.text('Salvar senha nova'));
      await tester.pumpAndSettle();
    }

    testWidgets('troca, avisa e volta para a conta', (tester) async {
      final (fakes, container) = await openPage(tester);

      await submit(tester, current: correctPassword, next: 'nova1234');

      expect(fakes.auth.passwordCalls, ['trocar:$correctPassword:nova1234:refresh-1']);
      expect(container.read(authProvider).value?.token, 'token-da-senha-nova');
      expect(find.textContaining('Senha trocada'), findsOneWidget);
      expect(find.text('Olá, ana'), findsOneWidget);
    });

    testWidgets('aceita uma frase sem números', (tester) async {
      final (fakes, _) = await openPage(tester);
      expect(find.text(newPasswordHint), findsOneWidget);

      await submit(tester, current: correctPassword, next: 'meu gato dorme cedo');

      expect(fakes.auth.passwordCalls, ['trocar:$correctPassword:meu gato dorme cedo:refresh-1']);
    });

    testWidgets('senha fácil mostra o motivo que veio da API', (tester) async {
      final (fakes, _) = await openPage(tester);
      fakes.auth.passwordError = const AppException('Essa senha é fácil de adivinhar.', statusCode: 400);

      await submit(tester, current: correctPassword, next: 'senha2026');

      expect(find.text('Essa senha é fácil de adivinhar.'), findsOneWidget);
    });

    testWidgets('senha atual errada mostra a mensagem e fica na tela', (tester) async {
      final (fakes, _) = await openPage(tester);
      fakes.auth.passwordError = const AppException('Senha atual incorreta', statusCode: 400);

      await submit(tester, current: 'errada', next: 'nova1234');

      expect(find.text('Senha atual incorreta'), findsOneWidget);
      expect(find.text('Salvar senha nova'), findsOneWidget);
    });

    testWidgets('senha fraca, repetida ou com confirmação diferente não é enviada', (tester) async {
      final (fakes, _) = await openPage(tester);

      await submit(tester, current: 'atual123', next: 'nova123');
      expect(find.text('Use pelo menos 8 caracteres'), findsOneWidget);
      await submit(tester, current: 'atual123', next: 'a' * 129);
      expect(find.text('Use no máximo 128 caracteres'), findsOneWidget);
      await submit(tester, current: 'atual123', next: 'atual123');
      expect(find.text('Escolha uma senha diferente da atual'), findsOneWidget);
      await submit(tester, current: 'atual123', next: 'nova1234', confirmation: 'outra123');
      expect(find.text('Senhas não conferem'), findsOneWidget);

      expect(fakes.auth.passwordCalls, isEmpty);
    });
  });

  group('esqueci a senha', () {
    Future<(Fakes, ProviderContainer)> openPage(WidgetTester tester, {String email = 'ana@exemplo.com'}) async {
      final fakes = Fakes();
      final container = await pumpPage(tester, const HomeShell(), fakes);
      await tester.tap(find.text('Conta'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
      await tester.ensureVisible(find.text('Esqueci a senha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Esqueci a senha'));
      await tester.pumpAndSettle();
      return (fakes, container);
    }

    Future<void> createPassword(WidgetTester tester) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Código'), ' abcd-2345 ');
      await tester.enterText(find.widgetWithText(TextFormField, 'Senha nova'), 'nova1234');
      await tester.enterText(find.widgetWithText(TextFormField, 'Confirmar senha nova'), 'nova1234');
      await tester.tap(find.text('Criar senha nova'));
      await tester.pumpAndSettle();
    }

    testWidgets('pede o código, cria a senha, entra e volta para a prancha', (tester) async {
      final (fakes, container) = await openPage(tester);

      await tester.tap(find.text('Enviar código'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Se ana@exemplo.com tiver uma conta'), findsOneWidget);
      await createPassword(tester);

      expect(fakes.auth.passwordCalls, ['pedir:ana@exemplo.com', 'criar:ana@exemplo.com:abcd-2345:nova1234:true']);
      expect(container.read(authProvider).value, isNotNull);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    });

    testWidgets('com um código já recebido, não pede outro', (tester) async {
      final (fakes, _) = await openPage(tester);

      await tester.tap(find.text('Já tenho um código'));
      await tester.pumpAndSettle();
      await createPassword(tester);

      expect(fakes.auth.passwordCalls, ['criar:ana@exemplo.com:abcd-2345:nova1234:true']);
    });

    testWidgets('e-mail inválido não é enviado, e o erro da API aparece', (tester) async {
      final (fakes, _) = await openPage(tester, email: 'ana');
      await tester.tap(find.text('Enviar código'));
      await tester.pumpAndSettle();
      expect(find.text('Email inválido'), findsOneWidget);
      expect(fakes.auth.passwordCalls, isEmpty);

      fakes.auth.passwordError = const AppException('A recuperação de senha por e-mail ainda não está disponível.', statusCode: 503);
      await tester.enterText(find.widgetWithText(TextFormField, 'Email').last, 'ana@exemplo.com');
      await tester.tap(find.text('Enviar código'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ainda não está disponível'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Código'), findsNothing);
    });
  });

  testWidgets('os textos dos componentes do Flutter ficam em português', (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: Fakes().overrides, retry: (_, _) => null, child: const SacaApp()));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(HomeShell));
    expect(Localizations.localeOf(context), const Locale('pt', 'BR'));
    expect(MaterialLocalizations.of(context).backButtonTooltip, 'Voltar');
    expect(MaterialLocalizations.of(context).pasteButtonLabel, 'Colar');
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

  testWidgets('"Editar prancha" aparece ao entrar; no modo edição surge "Adicionar imagem"', (tester) async {
    final fakes = Fakes();
    final container = await pumpPage(tester, const BoardPage(), fakes);
    expect(find.byTooltip('Editar prancha'), findsNothing);

    await container.read(authProvider.notifier).signIn(email: 'ana@exemplo.com', password: correctPassword);
    await tester.pumpAndSettle();
    expect(fakes.categories.calls, 2, reason: 'recarrega as imagens ao entrar');
    expect(find.text('Adicionar imagem'), findsNothing);

    await tester.tap(find.byTooltip('Editar prancha'));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar imagem'), findsOneWidget);

    // No modo edição, tocar numa imagem pessoal abre o menu em vez de falar.
    await tester.tap(find.text('água'));
    await tester.pumpAndSettle();
    expect(fakes.tts.spoken, isEmpty);
    expect(find.text('Editar'), findsOneWidget);
    Navigator.of(tester.element(find.text('Editar'))).pop();
    await tester.pumpAndSettle();

    await container.read(authProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(find.text('Adicionar imagem'), findsNothing);
    expect(container.read(editModeProvider), isFalse);
  });

  testWidgets('com PIN, o modo edição só abre com o número certo', (tester) async {
    final fakes = Fakes()..storeSession();
    fakes.pinStorage.pin = '1234';
    final container = await pumpPage(tester, const BoardPage(), fakes);

    await tester.tap(find.byTooltip('Editar prancha'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '9999');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('PIN incorreto'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '1234');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(container.read(editModeProvider), isTrue);

    await tester.tap(find.text('Concluir'));
    await tester.pumpAndSettle();
    expect(container.read(caregiverUnlockedProvider), isFalse, reason: 'sair do modo edição bloqueia de novo');
  });

  testWidgets('com PIN, as abas Ajustes e Conta pedem o número', (tester) async {
    final fakes = Fakes();
    fakes.pinStorage.pin = '1234';
    await pumpPage(tester, const HomeShell(), fakes);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    expect(find.text('Área do cuidador'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '1234');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);

    // Entre Ajustes e Conta não pede de novo.
    await tester.tap(find.text('Conta'));
    await tester.pumpAndSettle();
    expect(find.text('Área do cuidador'), findsNothing);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
  });

  testWidgets('faixa de frase: monta, fala a frase inteira e apaga', (tester) async {
    final fakes = Fakes();
    fakes.categories.categories = [
      const Category(
        id: 2,
        name: 'Frases',
        images: [
          ImageItem(id: 5, categoryId: 2, userId: null, name: 'eu', url: 'https://imagens.teste/eu.png'),
          ImageItem(id: 6, categoryId: 2, userId: null, name: 'quero', url: 'https://imagens.teste/quero.png'),
        ],
      ),
    ];
    await fakes.settingsStorage.writeAsync(const AppSettings(phraseBar: true));
    await pumpPage(tester, const BoardPage(), fakes);

    await tester.tap(find.text('eu'));
    await tester.tap(find.text('quero'));
    await tester.pumpAndSettle();
    expect(fakes.tts.spoken, ['eu', 'quero']);

    await tester.tap(find.byTooltip('Falar a frase'));
    await tester.pumpAndSettle();
    expect(fakes.tts.spoken.last, 'eu quero');

    await tester.tap(find.byTooltip('Apagar a última'));
    await tester.tap(find.byTooltip('Falar a frase'));
    await tester.pumpAndSettle();
    expect(fakes.tts.spoken.last, 'eu');
  });

  testWidgets('filtro por categoria mostra só as imagens dela', (tester) async {
    final fakes = Fakes();
    fakes.categories.categories = [
      ...fakes.categories.categories,
      const Category(
        id: 2,
        name: 'Comida',
        images: [ImageItem(id: 9, categoryId: 2, userId: null, name: 'pão', url: 'https://imagens.teste/pao.png')],
      ),
    ];
    await pumpPage(tester, const BoardPage(), fakes);
    expect(find.text('água'), findsOneWidget);
    expect(find.text('pão'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Comida'));
    await tester.pumpAndSettle();
    expect(find.text('água'), findsNothing);
    expect(find.text('pão'), findsOneWidget);
  });

  testWidgets('sem internet mostra as imagens salvas com o aviso', (tester) async {
    final fakes = Fakes();
    fakes.boardCache.saved[null] = fakes.categories.categories;
    fakes.categories.fail = true;
    await pumpPage(tester, const BoardPage(), fakes);

    expect(find.text('água'), findsOneWidget);
    expect(find.text('Sem conexão: mostrando as imagens salvas no aparelho.'), findsOneWidget);
  });

  testWidgets('cada imagem é um botão com o nome para leitores de tela', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpPage(tester, const BoardPage(), Fakes());

    expect(
      tester.getSemantics(find.ancestor(of: find.text('água'), matching: find.byType(Semantics)).first),
      matchesSemantics(label: 'água', isButton: true, hasTapAction: true, hasEnabledState: true, isEnabled: true, onTapHint: 'falar'),
    );
    handle.dispose();
  });

  testWidgets('Ajustes: o tamanho das imagens fica salvo', (tester) async {
    final fakes = Fakes();
    final container = await pumpPage(tester, const SettingsPage(), fakes);

    await tester.tap(find.text('Grande'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).tileSize, TileSize.large);
    expect(fakes.settingsStorage.read().tileSize, TileSize.large);
  });

  testWidgets('Ajustes: mostra o crédito e a licença dos símbolos', (tester) async {
    await pumpPage(tester, const SettingsPage(), Fakes());
    await tester.scrollUntilVisible(find.text('Símbolos da prancha'), 200);

    expect(find.textContaining('Mulberry Symbols, de Steve Lee, e OpenMoji'), findsOneWidget);
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);

    // A página tem o que a licença pede: os símbolos originais, a licença e o que mudou
    final opened = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.tap(find.text('Símbolos da prancha'));
    await tester.pumpAndSettle();
    expect(opened, ['https://github.com/t4zo/saca/blob/main/docs/SIMBOLOS.md']);
    expect(File('../docs/SIMBOLOS.md').existsSync(), isTrue);
  });

  testWidgets('Ajustes: criar PIN', (tester) async {
    final fakes = Fakes();
    await pumpPage(tester, const SettingsPage(), fakes);

    await tester.scrollUntilVisible(find.text('Proteger com PIN'), 200);
    await tester.tap(find.text('Proteger com PIN'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Novo PIN'), '4321');
    await tester.enterText(find.widgetWithText(TextField, 'Repita o PIN'), '4321');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(fakes.pinStorage.pin, '4321');
  });

  testWidgets('email em formato inválido não é enviado', (tester) async {
    final fakes = Fakes();
    await pumpPage(tester, const AccountPage(), fakes);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana-sem-arroba');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), correctPassword);
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Email inválido'), findsOneWidget);
    expect(fakes.auth.signInCalls, 0);
  });

  testWidgets('toque longo numa imagem pessoal abre editar/remover', (tester) async {
    final fakes = Fakes()..storeSession();
    await pumpPage(tester, const BoardPage(), fakes);

    await tester.longPress(find.text('água'));
    await tester.pumpAndSettle();

    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Remover'), findsOneWidget);
  });

  testWidgets('remover e desfazer: a imagem volta e a API não é chamada', (tester) async {
    final fakes = Fakes()..storeSession();
    await pumpPage(tester, const BoardPage(), fakes);

    await tester.longPress(find.text('água'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    expect(find.text('água removida.'), findsOneWidget);
    expect(find.text('água'), findsNothing);

    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(find.text('água'), findsOneWidget);
    expect(fakes.images.calls, isEmpty);
  });

  group('categoria da imagem', () {
    final category = find.byType(DropdownButtonFormField<int>);

    List<Category> categories({int imageCategory = 1, bool withPersonal = true}) => [
      for (final (id, name) in const [(1, 'Pessoal'), (3, 'Verbo'), (6, 'Social')])
        if (id != 1 || withPersonal)
          Category(
            id: id,
            name: name,
            images: [
              if (id == imageCategory) ImageItem(id: 1, categoryId: id, userId: 1, name: 'correr', url: 'https://imagens.teste/1.png'),
              if (id == 6) const ImageItem(id: 16, categoryId: 6, userId: null, name: 'Oi', url: 'https://imagens.teste/oi.png'),
            ],
          ),
    ];

    Future<Fakes> pumpBoard(WidgetTester tester, List<Category> categories) async {
      final fakes = Fakes()..storeSession();
      fakes.categories.categories = categories;
      await pumpPage(tester, const BoardPage(), fakes);
      await tester.tap(find.byTooltip('Editar prancha'));
      await tester.pumpAndSettle();
      return fakes;
    }

    Future<void> openNewImage(WidgetTester tester) async {
      await tester.tap(find.text('Adicionar imagem'));
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String name) async {
      await tester.tap(category);
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    Finder selected(String name) => find.descendant(of: category, matching: find.text(name));

    testWidgets('com "Todas", a imagem nova começa em "Pessoal"', (tester) async {
      await pumpBoard(tester, categories());
      await openNewImage(tester);

      expect(selected('Pessoal').hitTestable(), findsOneWidget);
    });

    testWidgets('com um filtro aberto, a imagem nova começa na categoria dele', (tester) async {
      await pumpBoard(tester, categories());
      await tester.tap(find.widgetWithText(ChoiceChip, 'Social'));
      await tester.pumpAndSettle();
      await openNewImage(tester);

      expect(selected('Social').hitTestable(), findsOneWidget);
    });

    testWidgets('se o filtro aberto fica vazio, a prancha volta para "Todas", e a imagem nova, para "Pessoal"', (tester) async {
      final fakes = await pumpBoard(tester, [
        ...categories(imageCategory: 3),
        const Category(
          id: 2,
          name: 'Pessoas',
          images: [ImageItem(id: 20, categoryId: 2, userId: null, name: 'Eu', url: 'https://imagens.teste/eu.png')],
        ),
      ]);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Verbo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('correr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remover'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6)); // O "Desfazer" expira.
      await tester.pumpAndSettle();
      expect(fakes.images.calls, ['remove:1']);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Todas')).selected, isTrue);

      await openNewImage(tester);

      expect(selected('Pessoal').hitTestable(), findsOneWidget);
    });

    testWidgets('oferece "Pessoal" mesmo com a prancha embutida, que não tem essa categoria', (tester) async {
      final fakes = Fakes()..storeSession();
      fakes.categories.fail = true;
      fakes.bundledBoard.categories = categories(withPersonal: false, imageCategory: 0);
      await pumpPage(tester, const BoardPage(), fakes);
      await tester.tap(find.byTooltip('Editar prancha'));
      await tester.pumpAndSettle();
      await openNewImage(tester);

      expect(selected('Pessoal').hitTestable(), findsOneWidget);
    });

    testWidgets('imagem nova vai para a categoria escolhida', (tester) async {
      const picker = MethodChannel('plugins.flutter.io/image_picker');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, (_) async => 'assets/images/logo.png');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, null));
      final fakes = await pumpBoard(tester, categories());
      await openNewImage(tester);
      await tester.tap(find.bySemanticsLabel('Escolher imagem'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Galeria'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Nome da Imagem'), 'pular');
      await choose(tester, 'Verbo');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(fakes.images.calls, ['create:3:pular']);
    });

    testWidgets('mover só a categoria, a partir de uma que não é "Pessoal"', (tester) async {
      final fakes = await pumpBoard(tester, categories(imageCategory: 3));
      await tester.tap(find.text('correr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(selected('Verbo').hitTestable(), findsOneWidget);

      await choose(tester, 'Social');
      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();

      expect(fakes.images.calls, ['update:1:correr:sem-arquivo:6']);
      expect(find.text('correr'), findsOneWidget);
    });

    testWidgets('o formulário cabe na horizontal com o teclado aberto', (tester) async {
      await pumpBoard(tester, categories());
      await openNewImage(tester);
      tester.view
        ..physicalSize = const Size(640, 360)
        ..devicePixelRatio = 1
        ..viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Salvar').hitTestable(), findsOneWidget);
    });

    testWidgets('imagem compartilhada não abre o menu de edição, nem em "Pessoal"', (tester) async {
      await pumpBoard(tester, [
        const Category(
          id: 1,
          name: 'Pessoal',
          images: [ImageItem(id: 30, categoryId: 1, userId: null, name: 'Oi', url: 'https://imagens.teste/oi.png')],
        ),
      ]);
      await tester.tap(find.text('Oi'));
      await tester.pumpAndSettle();

      expect(find.text('Editar'), findsNothing);
    });
  });

  group('erro ao escolher a imagem', () {
    const picker = MethodChannel('plugins.flutter.io/image_picker');

    Future<void> pick(WidgetTester tester, String source, Future<Object?> Function() result) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, (_) => result());
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, null));
      await tester.tap(find.bySemanticsLabel('Escolher imagem'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(source));
      await tester.pumpAndSettle();
    }

    for (final (code, source, message) in const [
      ('camera_access_denied', 'Câmera', 'O SACA está sem permissão para usar a câmera. Libere nos ajustes do aparelho ou escolha uma foto da galeria.'),
      ('camera_access_restricted', 'Câmera', 'O SACA está sem permissão para usar a câmera. Libere nos ajustes do aparelho ou escolha uma foto da galeria.'),
      ('no_available_camera', 'Câmera', 'Não há câmera disponível neste aparelho. Escolha uma foto da galeria.'),
      ('photo_access_denied', 'Galeria', 'O SACA está sem permissão para ver suas fotos. Libere nos ajustes do aparelho.'),
      ('photo_access_restricted', 'Galeria', 'O SACA está sem permissão para ver suas fotos. Libere nos ajustes do aparelho.'),
      ('invalid_image', 'Galeria', 'Não foi possível usar esta imagem. Tente novamente.'),
    ]) {
      testWidgets('$code mostra o motivo', (tester) async {
        await pumpPage(tester, const Scaffold(body: ImageFormSheet()), Fakes());

        await pick(tester, source, () async => throw PlatformException(code: code));

        expect(find.text(message), findsOneWidget);
      });
    }

    testWidgets('depois do erro da câmera, a foto da galeria é aceita e o aviso some', (tester) async {
      await pumpPage(tester, const Scaffold(body: ImageFormSheet()), Fakes());
      await pick(tester, 'Câmera', () async => throw PlatformException(code: 'no_available_camera'));

      await pick(tester, 'Galeria', () async => 'assets/images/logo.png');

      expect(find.textContaining('Não há câmera'), findsNothing);
      expect(find.byIcon(Icons.camera_alt), findsNothing);
    });
  });

  group('editar imagem pessoal', () {
    Future<Fakes> openEditForm(WidgetTester tester) async {
      final fakes = Fakes()..storeSession();
      await pumpPage(tester, const BoardPage(), fakes);
      await tester.longPress(find.text('água'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      return fakes;
    }

    testWidgets('mostra a imagem atual e renomeia sem reenviar o arquivo', (tester) async {
      final fakes = await openEditForm(tester);
      expect(find.bySemanticsLabel('Trocar imagem'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Nome da Imagem'), 'suco');
      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();

      expect(fakes.images.calls, ['update:1:suco:sem-arquivo']);
      expect(find.text('suco'), findsOneWidget);
    });

    testWidgets('sem mudanças, fecha sem chamar a API', (tester) async {
      final fakes = await openEditForm(tester);

      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();

      expect(fakes.images.calls, isEmpty);
      expect(find.text('Atualizar'), findsNothing);
    });

    testWidgets('o nome fica no limite da API', (tester) async {
      await openEditForm(tester);

      await tester.enterText(find.widgetWithText(TextFormField, 'Nome da Imagem'), 'a' * 80);
      await tester.pump();

      final field = tester.widget<TextField>(find.descendant(of: find.widgetWithText(TextFormField, 'Nome da Imagem'), matching: find.byType(TextField)));
      expect(field.controller!.text.length, 50);
    });
  });
}
