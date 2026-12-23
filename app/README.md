# SACA: app

> Esta é a pasta `app/` do monorepo SACA (veja o [README da raiz](../README.md)). Os comandos abaixo rodam a partir de `app/`.

App Flutter de Comunicação Alternativa e Aumentativa: uma prancha de imagens que fala o nome de cada imagem ao toque.

- Funciona sem internet, com a última versão da prancha salva no aparelho.
- Monta frases tocando em várias imagens.
- Tem voz, velocidade e tamanho das imagens ajustáveis.
- O modo edição pode ser protegido por um PIN do cuidador.

## Como rodar

1. Crie os arquivos de ambiente a partir do exemplo (eles não vão para o git):

   ```bash
   cp .env.example .env.development
   cp .env.example .env.production
   ```

   e preencha `API_URL` em cada um, com o prefixo de versão da API (ex.: `https://api.exemplo.com/v0`). Os valores ficam dentro do app compilado: **não coloque segredos** nesses arquivos.

2. Rode passando o arquivo de ambiente:

   ```bash
   flutter run --dart-define-from-file=.env.development
   ```

   No VS Code, as configurações de `.vscode/launch.json` já passam esse argumento.

3. Para gerar a versão das lojas:

   ```bash
   flutter build appbundle --dart-define-from-file=.env.production
   flutter build ipa --dart-define-from-file=.env.production
   ```

Sem `API_URL`, o app para logo na abertura com uma mensagem explicando o que falta.

### HTTP x HTTPS

- **Desenvolvimento** (`flutter run`, build debug): a `API_URL` pode usar `http://`, por exemplo para uma API rodando na sua máquina (`http://192.168.0.10:5000/v0`).
- **Profile e release** (lojas): só `https://`. O app recusa uma `API_URL` em `http://` ao abrir, e o Android e o iOS bloqueiam HTTP nesses builds.

A liberação de HTTP fica em `android/app/src/debug/AndroidManifest.xml` e em `ios/Runner/Info-Debug.plist` (usado só na configuração Debug). Se mudar o `ios/Runner/Info.plist`, faça a mesma mudança no `Info-Debug.plist`.

## Requisitos

- Flutter **3.47 ou mais novo** (testado com 3.50.3).
- Android: JDK 17. A assinatura de release usa `android/key.properties` (fora do git), com `storeFile`, `storePassword`, `keyAlias` e `keyPassword`. Sem esse arquivo, o build de release é assinado com a chave de debug e serve só para testes.
- iOS: Xcode recente, iOS 15 ou mais novo. As dependências nativas usam Swift Package Manager e não precisam de `pod install`.

### Política de privacidade (opcional)

Defina `PRIVACY_POLICY_URL` no arquivo de ambiente para mostrar o link "Política de privacidade" nos Ajustes. As lojas pedem esse link.

### Monitoramento de travamentos (opcional)

Defina `SENTRY_DSN` no arquivo de ambiente para enviar travamentos e erros não tratados ao [Sentry](https://sentry.io). Vazio, o Sentry nem é iniciado. O envio não inclui dados pessoais: IP, usuário, capturas de tela e hierarquia de telas ficam de fora.

## Testes

```bash
flutter test
```

`test/app_flow_test.dart` percorre o fluxo principal (falar, entrar, remover imagem e sair) com a API simulada. O mesmo fluxo roda num aparelho ou emulador:

```bash
flutter test integration_test --dart-define=API_URL=http://10.0.2.2:5000/v0
```

O código precisa estar formatado com `dart format lib test integration_test` (largura de 160, definida em `analysis_options.yaml`).

## CI e manutenção

- **CI** (`.github/workflows/app.yml`, na raiz do monorepo; só roda quando há mudanças em `app/`):
  - Em cada PR roda formatação, `flutter analyze`, `flutter test` e o build Android (APK debug, disponível como artefato).
  - O build iOS (sem assinatura) roda só nos commits do `main` ou manualmente, em Actions → App → "Run workflow", escolhendo o branch. As máquinas macOS do GitHub às vezes ficam sem vaga.
- **Dependabot** (`.github/dependabot.yml`, na raiz do monorepo): abre PRs de atualização do pub, do Gradle e das Actions (e também da API).
- **Mudanças**: registre em [CHANGELOG.md](CHANGELOG.md), na seção "Não publicado".

## Estrutura

```
lib/
  main.dart               ponto de entrada
  providers.dart          injeção de dependências (Riverpod)
  config/                 variáveis de ambiente (API_URL, SENTRY_DSN, PRIVACY_POLICY_URL)
  core/                   cliente HTTP único (token; 401 → renova a sessão e repete) e erros (AppException)
  data/models/            modelos imutáveis (User, Category, ImageItem)
  data/repositories/      acesso à API
  services/               sessão e PIN (armazenamento seguro), ajustes, cópia offline da prancha e das imagens, fala (TTS)
  state/                  estado do app: sessão, prancha (offline primeiro), ajustes, PIN, modo edição e frase
  ui/                     telas: abas "Prancha", "Ajustes" e "Conta", diálogos do PIN e componentes
test/                     testes (fakes.dart tem os dublês dos repositórios)
  flows/                  fluxo principal, usado também pelo integration_test
integration_test/         o mesmo fluxo num aparelho ou emulador
```

## Plano de melhorias

Veja [docs/PLANO_DE_MELHORIAS.md](docs/PLANO_DE_MELHORIAS.md).
