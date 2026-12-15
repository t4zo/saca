import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/config/environment.dart';
import 'package:saca/ui/app.dart';

/// Os erros já são mostrados com "Tentar novamente"; sem novas tentativas
/// automáticas em segundo plano.
Duration? _noAutomaticRetry(int retryCount, Object error) => null;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Environment.ensureConfigured();

  runApp(const ProviderScope(retry: _noAutomaticRetry, child: SacaApp()));
}
