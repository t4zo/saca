import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/ui/app.dart';

import '../fakes.dart';

/// Fluxo principal do app, do começo ao fim, com a API simulada:
/// abrir → falar uma imagem → entrar → modo edição → remover uma imagem
/// pessoal → sair.
///
/// Roda como teste de widget (`flutter test`) e também no aparelho,
/// por `integration_test/app_test.dart`.
void appFlowTests() {
  testWidgets('fluxo principal: falar, entrar, remover imagem e sair', (tester) async {
    final fakes = Fakes();
    await tester.pumpWidget(ProviderScope(overrides: fakes.overrides, retry: (_, _) => null, child: const SacaApp()));
    await tester.pumpAndSettle();

    // Abre na prancha, sem sessão: dá para falar, mas não para editar.
    expect(find.text('água'), findsOneWidget);
    expect(find.byTooltip('Editar prancha'), findsNothing);
    await tester.tap(find.text('água'));
    await tester.pump();
    expect(fakes.tts.spoken, ['água']);

    // Entra pela aba Conta e volta sozinho para a prancha.
    await tester.tap(find.text('Conta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@exemplo.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Senha'), correctPassword);
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    expect(fakes.storage.value, isNotNull, reason: 'a sessão fica salva para a próxima abertura');

    // Remove a imagem pessoal no modo edição; sem "Desfazer", apaga na API.
    await tester.tap(find.byTooltip('Editar prancha'));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar imagem'), findsOneWidget);
    await tester.tap(find.text('água'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remover'));
    await tester.pumpAndSettle();
    expect(find.text('água removida.'), findsOneWidget);
    expect(find.text('água'), findsNothing);
    await tester.pump(const Duration(seconds: 6)); // O "Desfazer" expira.
    await tester.pumpAndSettle();
    expect(fakes.images.calls, ['remove:1']);
    await tester.tap(find.text('Concluir'));
    await tester.pumpAndSettle();

    // Sai: a sessão salva é apagada e o botão de editar some.
    await tester.tap(find.text('Conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sair'));
    await tester.pumpAndSettle();
    expect(fakes.storage.value, isNull);
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
    await tester.tap(find.text('Prancha'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar prancha'), findsNothing);
  });

  testWidgets('reabrir com sessão salva já entra logado', (tester) async {
    final fakes = Fakes()..storeSession();
    await tester.pumpWidget(ProviderScope(overrides: fakes.overrides, retry: (_, _) => null, child: const SacaApp()));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Editar prancha'), findsOneWidget);
    await tester.tap(find.text('Conta'));
    await tester.pumpAndSettle();
    expect(find.text('Olá, ana'), findsOneWidget);
  });
}
