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

  static void ensureConfigured() {
    if (apiUrl.isEmpty) {
      throw StateError(
        'API_URL não definida. Rode com --dart-define-from-file=.env.development '
        '(veja .env.example).',
      );
    }
  }
}
