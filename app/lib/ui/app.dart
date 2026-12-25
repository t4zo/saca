import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/providers.dart';
import 'package:saca/ui/home_shell.dart';
import 'package:saca/ui/theme.dart';

class SacaApp extends ConsumerWidget {
  const SacaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Enquanto a sessão salva é restaurada, mostra só o carregamento.
    final restoringSession = ref.watch(authProvider.select((auth) => !auth.hasValue));

    return MaterialApp(
      title: 'SACA',
      debugShowCheckedModeBanner: false,
      // Textos dos componentes do Flutter (ex.: "Voltar", "Colar"), que sem isto
      // ficam em inglês.
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('pt', 'BR')],
      theme: buildSacaTheme(Brightness.light),
      darkTheme: buildSacaTheme(Brightness.dark),
      home: restoringSession ? const Scaffold(body: Center(child: CircularProgressIndicator())) : const HomeShell(),
    );
  }
}
