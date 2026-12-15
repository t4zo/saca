# SACA

App Flutter de Comunicação Alternativa e Aumentativa: uma prancha de imagens que fala o nome de cada imagem ao toque.

## Como rodar

1. Crie os arquivos de ambiente a partir do exemplo (eles não vão para o git):

   ```bash
   cp .env.example .env.development
   cp .env.example .env.production
   ```

   e preencha `API_URL` em cada um. Os valores ficam dentro do app compilado: **não coloque segredos** nesses arquivos.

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

- **Desenvolvimento** (`flutter run`, build debug): a `API_URL` pode usar `http://`, por exemplo para uma API rodando na sua máquina (`http://192.168.0.10:5000`).
- **Profile e release** (lojas): só `https://`. O app recusa uma `API_URL` em `http://` ao abrir, e o Android e o iOS bloqueiam HTTP nesses builds.

A liberação de HTTP fica em `android/app/src/debug/AndroidManifest.xml` e em `ios/Runner/Info-Debug.plist` (usado só na configuração Debug). Se mudar o `ios/Runner/Info.plist`, faça a mesma mudança no `Info-Debug.plist`.

## Requisitos

- Flutter **3.47 ou mais novo** (testado com 3.50.3).
- Android: JDK 17. A assinatura de release usa `android/key.properties` (fora do git), com `storeFile`, `storePassword`, `keyAlias` e `keyPassword`. Sem esse arquivo, o build de release é assinado com a chave de debug e serve só para testes.
- iOS: Xcode recente, iOS 15 ou mais novo. As dependências nativas usam Swift Package Manager e não precisam de `pod install`.

## Testes

```bash
flutter test
```

## Estrutura

```
lib/
  main.dart               ponto de entrada
  providers.dart          injeção de dependências (Riverpod)
  config/                 variáveis de ambiente (API_URL)
  core/                   cliente HTTP único (token, 401 → logout) e erros (AppException)
  data/models/            modelos imutáveis (User, Category, ImageItem)
  data/repositories/      acesso à API
  services/               armazenamento seguro da sessão e fala (TTS)
  state/                  estado do app: sessão (AuthNotifier) e prancha (BoardNotifier)
  ui/                     telas: abas "Prancha" e "Conta", formulários e componentes
test/                     testes (fakes.dart tem os dublês dos repositórios)
```

## Plano de melhorias

Veja [docs/PLANO_DE_MELHORIAS.md](docs/PLANO_DE_MELHORIAS.md).
