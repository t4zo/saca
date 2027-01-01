# SACA: app

> Esta é a pasta `app/` do monorepo SACA (veja o [README da raiz](../README.md)). Os comandos abaixo rodam a partir de `app/`.

App Flutter de Comunicação Alternativa e Aumentativa: uma prancha de imagens que fala o nome de cada imagem ao toque.

- Funciona sem internet, com a última versão da prancha salva no aparelho. Na primeira abertura, usa uma prancha básica que já vem no app (veja [docs/SIMBOLOS.md](../docs/SIMBOLOS.md)).
- Monta frases tocando em várias imagens.
- Tem voz, velocidade e tamanho das imagens ajustáveis.
- O modo edição pode ser protegido por um PIN do cuidador.
- Com uma conta, guarda imagens pessoais. A senha pode ser trocada no app ou recuperada por um código enviado por e-mail.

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

3. Para gerar a versão das lojas na sua máquina (o envio automático está em [Publicar nas lojas](#publicar-nas-lojas)):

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

Defina `PRIVACY_POLICY_URL` no arquivo de ambiente para mostrar o link "Política de privacidade" nos Ajustes. As lojas pedem esse link. A API publica a política em `/privacidade`.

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
  - O build iOS (sem assinatura) vem desligado, porque as máquinas macOS do GitHub quase nunca têm vaga. Para rodar, use Actions → App → "Run workflow", escolha o branch e marque a opção do iOS.
- **Dependabot** (`.github/dependabot.yml`, na raiz do monorepo): abre PRs de atualização do pub, do Gradle e das Actions (e também da API).
- **Mudanças**: registre em [CHANGELOG.md](CHANGELOG.md), na seção "Não publicado".

## Publicar nas lojas

O workflow `.github/workflows/app-release.yml` (na raiz do monorepo) envia uma versão para os testes das lojas: a trilha de **teste interno da Google Play** e o **TestFlight**. Ele usa o fastlane de `android/fastlane` e `ios/fastlane`. A ida para produção continua manual, em cada loja.

O **envio para o TestFlight vem desligado**: o job do iOS aparece como "skipped" até você ligá-lo (veja [Ligar e desligar o TestFlight](#ligar-e-desligar-o-testflight)). O build iOS sem assinatura do CI também só roda a pedido.

### Gerar uma versão

1. No `pubspec.yaml`, suba o `version`. O número depois do `+` (build) precisa crescer a cada envio: as duas lojas recusam um build repetido. No [CHANGELOG.md](CHANGELOG.md), troque "Não publicado" pela versão nova.
2. Faça o merge no `main`. Se o PR também mudou a API, espere o deploy do workflow API terminar.
3. Crie a tag `app-v` + a versão sem o build (para `0.4.0+42`, `app-v0.4.0`) no commit do `main`:

   ```bash
   git tag app-v0.4.0 origin/main
   ```

   ```bash
   git push origin app-v0.4.0
   ```

   Criar uma release no GitHub com essa tag tem o mesmo efeito.
4. Antes de compilar, o workflow confere:
   - se a tag bate com a versão do `pubspec.yaml`;
   - se o commit está no `main`;
   - se a API em produção já tem as mudanças de `api/` desse commit (pelo commit que o `/health` mostra);
   - `flutter analyze` e `flutter test`.

   Depois, Android e iOS (se ligado) rodam em paralelo, e um não espera o outro.
5. Teste a versão no aparelho e promova:
   - **Google Play:** Play Console → Teste interno → promover a versão para Produção.
   - **App Store:** App Store Connect → nova versão → escolher o build do TestFlight → enviar para revisão.

Se um job falhar, corrija e rode de novo só ele (Actions → "Re-run failed jobs"). Um job que já tinha enviado o build falha na segunda vez, porque a loja não aceita o mesmo build duas vezes; isso é esperado. Se a máquina macOS do GitHub ficar sem vaga, rode de novo só o job TestFlight.

### Configurar (uma vez)

Em **Settings → Environments**, crie o environment `lojas`:

- **Deployment branches and tags:** só as tags `app-v*`.
- **Required reviewers:** você. Assim, cada envio espera a sua aprovação na página do workflow.

Nesse environment, cadastre as **variáveis** abaixo. Elas vão dentro do app compilado e não são segredo:

| Variável | Valor |
|---|---|
| `API_URL` | O mesmo do seu `.env.production`, com `https://` e o prefixo de versão (ex.: `https://api.exemplo.com/v0`). |
| `SENTRY_DSN` | Opcional. |
| `PRIVACY_POLICY_URL` | Opcional. |

E os **secrets**:

| Secret | O que é |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | A keystore de upload (a do seu `android/key.properties`), em base64. |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Os mesmos valores de `storePassword`, `keyAlias` e `keyPassword` do `android/key.properties`. |
| `PLAY_SERVICE_ACCOUNT_JSON` | O conteúdo do arquivo JSON da chave de uma conta de serviço do Google Cloud. Na Play Console, em "Usuários e permissões", convide o e-mail dessa conta com permissão para publicar versões do SACA. |
| **Só com o TestFlight ligado:** | |
| `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_API_ISSUER_ID` | Os IDs de uma chave da API do App Store Connect (Users and Access → Integrations → App Store Connect API), com o papel App Manager. |
| `APP_STORE_CONNECT_API_KEY_BASE64` | O arquivo `.p8` dessa chave, em base64. A Apple deixa baixar esse arquivo uma vez só. |
| `IOS_DIST_CERTIFICATE_BASE64`, `IOS_DIST_CERTIFICATE_PASSWORD` | O certificado **Apple Distribution** exportado do Acesso às Chaves como `.p12`, em base64, e a senha escolhida na exportação. |
| `IOS_PROVISIONING_PROFILE_BASE64` | Um perfil de distribuição **App Store** do `xyz.saca`, feito com esse certificado, em base64. O nome e o time do perfil o workflow lê do próprio arquivo. |

Com o [GitHub CLI](https://cli.github.com), os arquivos vão direto para o secret, sem passar pela área de transferência:

```bash
base64 < caminho/da/upload-keystore.jks | gh secret set ANDROID_KEYSTORE_BASE64 --env lojas
```

Faça o mesmo com o `.p8` (`APP_STORE_CONNECT_API_KEY_BASE64`), o `.p12` (`IOS_DIST_CERTIFICATE_BASE64`) e o `.mobileprovision` (`IOS_PROVISIONING_PROFILE_BASE64`). O JSON da Play vai sem base64:

```bash
gh secret set PLAY_SERVICE_ACCOUNT_JSON --env lojas < caminho/da/chave.json
```

As senhas do `key.properties` são lidas como arquivo de propriedades do Java: evite `\` nelas.

O certificado de distribuição e o perfil vencem uma vez por ano. Quando renovar, atualize os dois secrets do iOS.

### Ligar e desligar o TestFlight

O job do iOS só roda quando a variável `IOS_RELEASE_ENABLED` vale `true`. Ela é uma variável **do repositório** (Settings → Secrets and variables → Actions → aba Variables → Repository variables), e não do environment `lojas`: o GitHub decide se o job roda antes de entrar no environment, e nessa hora só enxerga as variáveis do repositório.

Para ligar, depois de cadastrar os secrets do iOS:

```bash
gh variable set IOS_RELEASE_ENABLED --body true
```

Para desligar, apague a variável (ou dê a ela qualquer valor diferente de `true`):

```bash
gh variable delete IOS_RELEASE_ENABLED
```

A mudança vale a partir da próxima tag. O primeiro job do workflow mostra no resumo se o TestFlight estava ligado ou não. Publicar na App Store exige uma conta paga no Apple Developer Program.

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
