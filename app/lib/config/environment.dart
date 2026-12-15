import 'package:flutter/foundation.dart';

/// Configuração de ambiente lida em tempo de compilação.
///
/// Passe os valores com `--dart-define-from-file`, por exemplo:
///
/// ```
/// flutter run --dart-define-from-file=.env.development
/// flutter build appbundle --dart-define-from-file=.env.production
/// ```
///
/// Os valores ficam no binário: nunca coloque segredos aqui.
class Environment {
  static const String apiUrl = String.fromEnvironment('API_URL');

  /// DSN do Sentry. Vazio desliga o envio de erros (padrão no desenvolvimento).
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');

  /// Endereço da política de privacidade (mostrado nos Ajustes, se definido).
  static const String privacyPolicyUrl = String.fromEnvironment('PRIVACY_POLICY_URL');

  static String get name => kReleaseMode ? 'production' : (kProfileMode ? 'profile' : 'development');

  static void ensureConfigured() => validateApiUrl(apiUrl, isDevelopment: kDebugMode);

  /// HTTP sem criptografia só é aceito em desenvolvimento (build debug).
  /// Nos builds profile e release a API precisa usar HTTPS.
  @visibleForTesting
  static void validateApiUrl(String url, {required bool isDevelopment}) {
    if (url.isEmpty) {
      throw StateError(
        'API_URL não definida. Rode com --dart-define-from-file=.env.development '
        '(veja .env.example).',
      );
    }

    final uri = Uri.tryParse(url);
    final scheme = uri?.scheme.toLowerCase();
    if (scheme != 'https' && !(isDevelopment && scheme == 'http')) {
      throw StateError(isDevelopment ? 'API_URL inválida: "$url". Use http:// ou https://.' : 'API_URL precisa usar https:// fora do desenvolvimento: "$url".');
    }
  }
}
