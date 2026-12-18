import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saca/config/environment.dart';
import 'package:saca/providers.dart';
import 'package:saca/services/settings_storage.dart';
import 'package:saca/ui/app.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Os erros já são mostrados com "Tentar novamente"; sem novas tentativas
/// automáticas em segundo plano.
Duration? _noAutomaticRetry(int retryCount, Object error) => null;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Environment.ensureConfigured();

  final settingsStorage = await SettingsStorage.load();
  final app = ProviderScope(retry: _noAutomaticRetry, overrides: [settingsStorageProvider.overrideWithValue(settingsStorage)], child: const SacaApp());

  if (Environment.sentryDsn.isEmpty) {
    runApp(app);
    return;
  }

  // Envia travamentos e erros não tratados ao Sentry, sem dados pessoais:
  // nada de IP, usuário, capturas de tela ou hierarquia de telas.
  await SentryFlutter.init((options) {
    options.dsn = Environment.sentryDsn;
    options.environment = Environment.name;
    options.sendDefaultPii = false;
    options.attachScreenshot = false;
    options.attachViewHierarchy = false;
  }, appRunner: () => runApp(app));
}
