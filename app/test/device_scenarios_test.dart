// Os cenários do checklist de teste em aparelho, simulados com a API falsa.
// Não substituem o teste num aparelho de verdade (motor de voz, câmera,
// TalkBack/VoiceOver reais), mas cobrem a lógica e a interface de cada um.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/data/models/app_settings.dart';
import 'package:saca/data/models/category.dart';
import 'package:saca/data/models/image_item.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/board_cache.dart';
import 'package:saca/ui/app.dart';

import 'fakes.dart';

Future<void> pumpApp(WidgetTester tester, Fakes fakes) async {
  await tester.pumpWidget(ProviderScope(overrides: fakes.overrides, retry: (_, _) => null, child: const SacaApp()));
  await tester.pumpAndSettle();
}

/// Toca numa aba da barra de navegação.
Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}

/// Rola a lista até o item ficar inteiro na tela (fora de baixo da barra de abas).
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> enterPin(WidgetTester tester, String pin) async {
  await tester.enterText(find.widgetWithText(TextField, 'PIN'), pin);
  await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
  await tester.pumpAndSettle();
}

void main() {
  group('1. modo avião depois de usar com internet', () {
    test('a prancha baixada fica no disco e abre sem internet', () async {
      final directory = await Directory.systemTemp.createTemp('saca_cache');
      addTearDown(() => directory.delete(recursive: true));
      final diskCache = BoardCache(baseDirectory: () async => directory);

      // Primeira abertura, com internet.
      final online = Fakes();
      final first = ProviderContainer.test(
        overrides: [...online.overrides.where((o) => !'$o'.contains('BoardCache')), boardCacheProvider.overrideWithValue(diskCache)],
      );
      expect((await first.read(boardProvider.future)).isFromCache, isFalse);
      first.dispose();
      expect(File('${directory.path}/board_cache/board_anon.json').existsSync(), isTrue);

      // App fechado; abre de novo em modo avião.
      final offline = Fakes()..categories.fail = true;
      final second = ProviderContainer.test(
        overrides: [...offline.overrides.where((o) => !'$o'.contains('BoardCache')), boardCacheProvider.overrideWithValue(diskCache)],
        retry: (_, _) => null,
      );
      final subscription = second.listen(boardProvider, (_, _) {});
      final board = await second.read(boardProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(board.images().single.name, 'água');
      expect(second.read(boardProvider).value!.isFromCache, isTrue, reason: 'a busca em segundo plano falhou');
      subscription.close();
    });

    testWidgets('a tela mostra as imagens, o aviso e volta ao normal ao reconectar', (tester) async {
      final fakes = Fakes();
      fakes.boardCache.saved[null] = fakes.categories.categories;
      fakes.categories.fail = true;
      await pumpApp(tester, fakes);

      expect(find.text('água'), findsOneWidget);
      expect(find.text('Sem conexão: mostrando as imagens salvas no aparelho.'), findsOneWidget);

      // Ainda sem internet: "Atualizar" falha sem travar nem sumir com as imagens.
      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();
      expect(find.text('água'), findsOneWidget);

      fakes.categories.fail = false;
      await tester.tap(find.text('Atualizar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem conexão'), findsNothing);
    });
  });

  group('2. criar o PIN e usar "Esqueci o PIN"', () {
    testWidgets('cria o PIN nos Ajustes; voltar à prancha bloqueia', (tester) async {
      final fakes = Fakes();
      await pumpApp(tester, fakes);

      await tapTab(tester, 'Ajustes');
      await scrollTo(tester, find.text('Proteger com PIN'));
      await tester.tap(find.text('Proteger com PIN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Novo PIN'), '12');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Use de 4 a 8 números'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Novo PIN'), '2468');
      await tester.enterText(find.widgetWithText(TextField, 'Repita o PIN'), '2460');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Os PINs não conferem'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Repita o PIN'), '2468');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(fakes.pinStorage.pin, '2468');

      await tapTab(tester, 'Prancha');
      await tapTab(tester, 'Ajustes');
      expect(find.text('Área do cuidador'), findsOneWidget);
      await enterPin(tester, '2468');
      expect(find.text('Proteger com PIN'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
    });

    testWidgets('esqueci o PIN, logado: senha errada recusa; senha certa remove o PIN', (tester) async {
      final fakes = Fakes()..storeSession();
      fakes.pinStorage.pin = '2468';
      await pumpApp(tester, fakes);

      await tapTab(tester, 'Conta');
      await tester.tap(find.text('Esqueci o PIN'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Senha'), 'errada');
      await tester.tap(find.text('Remover PIN'));
      await tester.pumpAndSettle();
      expect(find.text('Senha incorreta'), findsOneWidget);
      expect(fakes.pinStorage.pin, '2468');

      await tester.enterText(find.widgetWithText(TextField, 'Senha'), correctPassword);
      await tester.tap(find.text('Remover PIN'));
      await tester.pumpAndSettle();
      expect(fakes.pinStorage.pin, isNull);
      expect(find.text('Olá, ana'), findsOneWidget, reason: 'entra na aba direto');
    });

    testWidgets('esqueci o PIN, sem conta: explica o que fazer e continua bloqueado', (tester) async {
      final fakes = Fakes();
      fakes.pinStorage.pin = '2468';
      await pumpApp(tester, fakes);

      await tapTab(tester, 'Ajustes');
      await tester.tap(find.text('Esqueci o PIN'));
      await tester.pumpAndSettle();
      expect(find.textContaining('apagar os dados do app'), findsOneWidget);
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      expect(fakes.pinStorage.pin, '2468');
    });
  });

  group('3. remover uma imagem e desfazer', () {
    testWidgets('desfazer devolve a imagem; deixar expirar apaga na API', (tester) async {
      final fakes = Fakes()..storeSession();
      await pumpApp(tester, fakes);
      await tester.tap(find.byTooltip('Editar prancha'));
      await tester.pumpAndSettle();

      Future<void> remove() async {
        await tester.tap(find.text('água'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remover'));
        await tester.pumpAndSettle();
      }

      await remove();
      expect(find.text('água'), findsNothing);
      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();
      expect(find.text('água'), findsOneWidget);
      expect(fakes.images.calls, isEmpty);

      await remove();
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(fakes.images.calls, ['remove:1']);
      expect(find.text('água'), findsNothing);
    });
  });

  group('4. montar e falar uma frase', () {
    testWidgets('liga nos Ajustes, monta, apaga a última, limpa e desliga', (tester) async {
      final fakes = Fakes();
      fakes.categories.categories = [
        Category(
          id: 2,
          name: 'Frases',
          images: [
            for (final (i, name) in ['eu', 'quero', 'água'].indexed) ImageItem(id: 10 + i, categoryId: 2, userId: null, name: name, url: name),
          ],
        ),
      ];
      await pumpApp(tester, fakes);
      expect(find.byTooltip('Falar a frase'), findsNothing, reason: 'desligada por padrão');

      await tapTab(tester, 'Ajustes');
      await tester.tap(find.text('Montar frases'));
      await tester.pumpAndSettle();
      await tapTab(tester, 'Prancha');
      expect(find.text('Toque nas imagens para montar uma frase'), findsOneWidget);

      for (final word in ['eu', 'quero', 'água']) {
        await tester.tap(find.text(word).last);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Falar a frase'));
      expect(fakes.tts.spoken.last, 'eu quero água');

      await tester.tap(find.byTooltip('Apagar a última'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Falar a frase'));
      expect(fakes.tts.spoken.last, 'eu quero');

      await tester.tap(find.byTooltip('Limpar a frase'));
      await tester.pumpAndSettle();
      expect(find.text('Toque nas imagens para montar uma frase'), findsOneWidget);
      expect(fakes.settingsStorage.read().phraseBar, isTrue, reason: 'a escolha fica salva');
    });
  });

  group('5. trocar a voz', () {
    testWidgets('voz, velocidade e tom chegam ao motor de fala e ficam salvos', (tester) async {
      final fakes = Fakes();
      await pumpApp(tester, fakes);
      expect(fakes.tts.applied, [const AppSettings()], reason: 'os ajustes salvos valem desde a abertura');
      await tapTab(tester, 'Ajustes');

      await scrollTo(tester, find.text('Padrão do aparelho'));
      await tester.tap(find.text('Padrão do aparelho'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('pt-br-x-voz (pt-BR)').last);
      await tester.pumpAndSettle();
      expect(fakes.tts.applied.last.voiceName, 'pt-br-x-voz');
      expect(fakes.tts.applied.last.voiceLocale, 'pt-BR');

      await tester.scrollUntilVisible(find.textContaining('Velocidade:'), -100);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider).first, const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(fakes.tts.applied.last.speechRate, greaterThan(AppSettings.defaultSpeechRate));
      expect(find.text('Velocidade: Mais rápido'), findsOneWidget);

      await tester.tap(find.text('Testar voz'));
      expect(fakes.tts.spoken.last, 'Olá! Esta é a voz da prancha.');

      expect(fakes.settingsStorage.read().voiceName, 'pt-br-x-voz');
      await tester.tap(find.text('Restaurar padrão'));
      await tester.pumpAndSettle();
      expect(fakes.tts.applied.last, const AppSettings());
    });
  });

  group('6. TalkBack e VoiceOver (verificações automáticas de acessibilidade)', () {
    Future<void> checkGuidelines(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    for (final brightness in Brightness.values) {
      testWidgets('alvos de toque, rótulos e contraste em todas as abas (${brightness.name})', (tester) async {
        final handle = tester.ensureSemantics();
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final fakes = Fakes()..storeSession();
        await fakes.settingsStorage.writeAsync(const AppSettings(phraseBar: true));
        await pumpApp(tester, fakes);

        await tester.tap(find.text('água'));
        await tester.pumpAndSettle();
        await checkGuidelines(tester);

        await tester.tap(find.byTooltip('Editar prancha'));
        await tester.pumpAndSettle();
        await checkGuidelines(tester);
        await tester.tap(find.text('Concluir'));
        await tester.pumpAndSettle();

        for (final tab in ['Ajustes', 'Conta']) {
          await tapTab(tester, tab);
          await checkGuidelines(tester);
        }
        handle.dispose();
      });
    }

    testWidgets('fonte ampliada (200%) não quebra a prancha nem os Ajustes', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final fakes = Fakes()..storeSession();
      await fakes.settingsStorage.writeAsync(const AppSettings(phraseBar: true, tileSize: TileSize.small));
      await pumpApp(tester, fakes);
      expect(tester.takeException(), isNull);

      for (final tab in ['Ajustes', 'Conta']) {
        await tapTab(tester, tab);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('o leitor de tela lê a frase e os botões da faixa', (tester) async {
      final handle = tester.ensureSemantics();
      final fakes = Fakes();
      await fakes.settingsStorage.writeAsync(const AppSettings(phraseBar: true));
      await pumpApp(tester, fakes);
      await tester.tap(find.text('água'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Frase: água'), findsOneWidget);
      for (final label in ['Falar a frase', 'Apagar a última', 'Limpar a frase']) {
        expect(tester.getSemantics(find.byTooltip(label)), isSemantics(tooltip: label, isButton: true, isEnabled: true, hasTapAction: true), reason: label);
      }
      handle.dispose();
    });
  });
}
