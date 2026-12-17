# Plano de melhorias do app SACA

> Levantamento feito em 15/12/2026 sobre o commit `e76ec75`.
> Base: leitura de todo o código em `lib/`, `test/`, `android/`, `ios/` e `pubspec.*`, mais as versões atuais publicadas no pub.dev.
> **Não verificado:** o app não foi compilado nem executado (não há Flutter SDK neste ambiente). Os arquivos `.env.*` e o backend não estão no repositório.

---

## 1. Diagnóstico rápido

| Item | Situação atual |
|---|---|
| Última mudança de funcionalidade | Maio de 2023 (null safety + Flutter 3.10). De 2024 a 2026 só houve ajustes de build e SDK. |
| Tamanho | ~2.000 linhas de Dart, 5 telas, 3 repositórios HTTP |
| Flutter / Dart | O lock exige Flutter ≥ 3.35.6. O estável atual é o **3.50.3** (Dart 3.14.3). |
| Constraint do SDK | `sdk: '>=2.12.0 <4.0.0'` — continua aceitando Dart 2.12 de 2021 |
| Testes | 1 arquivo, que é o teste padrão do "contador" do template do Flutter e **falha** |
| Lint / análise estática | Não há `analysis_options.yaml` nem `flutter_lints` |
| CI/CD | Não existe |
| README | É o texto padrão do `flutter create` |
| Versão | `0.3.0+41`. No commit `2cee7e8` a versão **regrediu** de `1.3.5+35` para `0.3.0+36` (a publicada nas lojas é a 0.3.0). |

Pelo código, o SACA é uma prancha de **Comunicação Alternativa e Aumentativa (CAA)**. Há uma grade de imagens, e tocar numa imagem fala o nome dela via TTS em pt-BR. Usuários logados podem adicionar, editar e remover imagens da categoria "Pessoal". Esse contexto pesa nas prioridades abaixo: funcionar sem internet, responder rápido ao toque e ser acessível são requisitos centrais, não detalhes.

**Legenda de esforço:** P = até meio dia · M = 1 a 3 dias · G = mais de 3 dias

---

## 2. Fase 0 — Correções urgentes (segurança e bugs que o usuário sente)

Faça isso **antes** de qualquer atualização grande, em PRs pequenos.

> **Status (15/12/2026):** implementada no branch `claude/vigilant-pascal-cgwnj3`, com 28 testes automatizados. Pendências:
> - **S4:** o app continua enviando `roles: ['User']`, porque não dá para saber se a API exige o campo. A correção real é na API (seção 7).
> - **B16:** o botão "Esqueceu a senha?" foi escondido. A recuperação de senha depende de um endpoint na API.
> - **S1/S2:** HTTP só é permitido nos builds de desenvolvimento (debug). Profile e release exigem HTTPS. Certificado autoassinado não é aceito em nenhum build.
> - Testado com `flutter analyze` e `flutter test` (Flutter 3.50.3). **Não** foi testado em aparelho ou emulador.

### 2.1 Segurança

| # | Problema | Onde | Correção | Esforço |
|---|---|---|---|---|
| S1 | **A verificação de certificado TLS está desligada no app inteiro, inclusive em produção.** `badCertificateCallback => true` aceita qualquer certificado, o que permite ataque man-in-the-middle e expõe a senha e o token. | `lib/main.dart:12-19, 23` | Remover `MyHttpOverrides`. Se o certificado de desenvolvimento for autoassinado, liberar só em `kDebugMode` e só para o host de dev. Garantir um certificado válido no servidor (Let's Encrypt). | P |
| S2 | Tráfego HTTP sem criptografia liberado nas duas plataformas | `android/app/src/main/AndroidManifest.xml:17` (`usesCleartextTraffic`), `ios/Runner/Info.plist:46` (`NSAllowsArbitraryLoads`) | Remover as duas liberações. A API já usa HTTPS desde o commit `fc5e607`. | P |
| S3 | O token JWT e os dados do usuário ficam em texto puro no `SharedPreferences` | `lib/notifiers/session.notifier.dart:70-75` | Guardar o token com `flutter_secure_storage` (Keychain/Keystore). No `SharedPreferences`, guardar no máximo dados não sensíveis. | P |
| S4 | O cadastro envia `roles: ['User']` a partir do cliente. Se o backend confiar nesse campo, qualquer pessoa pode se registrar como admin. | `lib/repositories/user.repository.dart:40, 48` | Remover do app **e** confirmar que a API ignora `roles` no signup. | P |
| S5 | O logout chama `preferences.clear()` e apaga **todas** as preferências do app | `lib/notifiers/session.notifier.dart:84` | Remover só a chave da sessão. | P |
| S6 | A senha passa por `.trim()` antes de ser enviada, então uma senha com espaço no início ou no fim nunca confere | `lib/views/signin.view.dart:99`, `lib/views/signup.view.dart:101, 119` | Não alterar a senha digitada. | P |
| S7 | Os arquivos `.env.*` são empacotados como *asset*, e qualquer um pode lê-los descompactando o APK. Além disso, eles estão no `.gitignore` mas declarados no `pubspec.yaml`, então **um clone novo do repositório não compila**. | `pubspec.yaml` (assets), `.gitignore`, `lib/environment.dart` | Trocar por `--dart-define-from-file=env/prod.json` e `String.fromEnvironment`. Versionar um `env/example.json`. Nunca colocar segredos no app. | P |

### 2.2 Bugs

| # | Problema | Onde | Correção | Esforço |
|---|---|---|---|---|
| B1 | **"Sair" não encerra a sessão de verdade.** `setSessionAsync` e `tryAutoLoginAsync` sobrescrevem o estado sem o `authTimer`, e `logoutAsync` só limpa a sessão salva quando `authTimer != null`, ou seja, nunca. Ao reabrir o app, o usuário volta logado, **inclusive depois de remover a própria conta**. | `lib/notifiers/session.notifier.dart:77, 80-88, 106` | Reescrever a sessão (veja a seção 4.3). Correção mínima: sempre apagar a chave `@session` no logout. | P |
| B2 | O logout automático nunca funciona: usa `Duration(hours: X)` com X em **segundos**, é chamado antes de `expiryDate` ser definido, e a validade de 24 h é inventada pelo cliente. | `lib/notifiers/session.notifier.dart:32-39, 67-68` | Ler o `exp` do próprio JWT (ou um `expiresIn` vindo da API). Tratar o 401 num interceptor. | P |
| B3 | **O app trava sem internet.** `error.response!.data['detail']` quebra quando não há resposta (offline, timeout, DNS) ou quando o corpo não é JSON. | `lib/repositories/user.repository.dart:34, 61, 85` | Tratar `DioException` por tipo e mostrar "Sem conexão", "Servidor indisponível" etc. | P |
| B4 | Quando salvar uma imagem dá erro, o app trava: `_scaffoldKey` nunca é ligado a um widget, então o `!` estoura. A mensagem também é sempre "Categoria não encontrada", seja qual for o erro. | `lib/widgets/create_update_image.modal.dart:29, 271-273` | Usar `ScaffoldMessenger.of(context)` e mostrar a mensagem real. | P |
| B5 | Depois do login ou cadastro, `Navigator.pushNamed('/categories')` cai no `onGenerateRoute`, que empilha **outra** `TabsScreen`. O botão voltar leva de volta à tela de login. | `lib/views/signin.view.dart:193`, `lib/views/signup.view.dart:134`, `lib/main.dart:56-64` | Trocar de aba em vez de navegar, ou usar roteamento com redirect por autenticação (seção 4.4). | P |
| B6 | `FutureBuilder(future: getAllAsync())` dentro do `build()` dispara uma nova busca na API a cada rebuild (abrir o teclado, girar a tela). Os erros são ignorados e a grade fica vazia sem explicação. | `lib/views/images.view.dart:23`, `lib/views/categories.view.dart:24` | `AsyncNotifier` + `ref.watch(...).when(loading/error/data)`. | M |
| B7 | O botão "+" (adicionar imagem) usa `ref.read`, então não aparece nem some ao entrar ou sair | `lib/views/images.view.dart:77` | Usar `ref.watch`. | P |
| B8 | **A primeira fala sai com o idioma padrão do aparelho.** A configuração do TTS (pt-BR, velocidade) só roda no `setStartHandler`, isto é, depois que a fala já começou. A voz "Karen" é uma voz em inglês (en-AU) do iOS; a voz pt-BR é "Luciana". | `lib/services/tts.service.dart:9-23` | Configurar no início e com `await`, sem forçar o nome da voz (ou escolher pelo locale). Chamar `stop()` antes de cada `speak()`. | P |
| B9 | **No iOS, o app fecha ao abrir a câmera ou a galeria**, porque faltam `NSCameraUsageDescription` e `NSPhotoLibraryUsageDescription`. Além disso, `CADisableMinimumFrameDurationOnPhone` está dentro do dicionário errado (`NSAppTransportSecurity`). | `ios/Runner/Info.plist:44-51` | Adicionar os textos de permissão e mover a chave para a raiz. | P |
| B10 | O cadastro faz login duas vezes: `signUpAsync` já define o usuário e, em seguida, a tela chama `signInAsync` | `lib/views/signup.view.dart:156`, `lib/notifiers/session.notifier.dart:50-57` | Usar um fluxo só. | P |
| B11 | "Remover conta" desloga mesmo quando a remoção falha. O spinner do diálogo nunca aparece, porque o `setState` é do pai e não reconstrói o diálogo. | `lib/views/signin.view.dart:208-225` | Checar o resultado antes de deslogar. Deixar o estado de carregamento dentro do próprio diálogo. | P |
| B12 | As telas de login e cadastro têm altura fixa (`size.height - padding.top - 56`), o que causa overflow em telas pequenas, na horizontal, com o teclado aberto ou com fonte grande | `lib/views/signin.view.dart:55`, `lib/views/signup.view.dart:37` | Usar `LayoutBuilder` com `ConstrainedBox(minHeight)` ou um layout rolável sem altura fixa. | P |
| B13 | **O toque que fala a palavra tem cerca de 300 ms de atraso.** Quando o mesmo `GestureDetector` tem `onTap` e `onDoubleTap`, o Flutter espera para descartar o toque duplo. Numa prancha de comunicação, isso se sente. | `lib/views/images.view.dart:47-50` | Tirar o toque duplo. Editar via menu, toque longo ou um "modo edição" (seção 6). | P |
| B14 | Cada foto escolhida é copiada para a pasta de documentos e nunca é apagada, então o armazenamento cresce sem limite | `lib/widgets/create_update_image.modal.dart:225-233` | Usar o arquivo temporário do `image_picker` direto, ou apagar a cópia depois do upload. | P |
| B15 | O envio da imagem monta o tipo como `MediaType("image", ext)`, o que gera `image/jpg` (inválido, o correto é `image/jpeg`) e falha com HEIC. Também define `contentType: json` numa requisição multipart (**verificar** se o Dio sobrescreve). | `lib/repositories/image.repository.dart:24-44, 58-75` | Detectar o MIME pelo conteúdo (pacote `mime`) e não definir `contentType` em `FormData`. | P |
| B16 | "Esqueceu a senha?" não faz nada | `lib/views/signin.view.dart:227` | Implementar (depende da API) ou esconder o botão. | M |
| B17 | Sem login, as requisições saem com `Authorization: Bearer null` | `lib/repositories/category.repository.dart:24` | Enviar o cabeçalho só quando houver token (interceptor). | P |

---

## 3. Fase 1 — Atualização da plataforma (toolchain e dependências)

> **Status (15/12/2026):** implementada. Android e iOS foram regenerados a partir do template do Flutter 3.50 e as dependências foram atualizadas. O APK de debug e o de release compilam (`targetSdk 36`; HTTP liberado só no debug). Pendências:
> - O iOS **não foi compilado** (não há Xcode neste ambiente). O bundle id do iOS passou a ser `xyz.saca`, igual ao Android. O antigo, `com.example.saca`, não é aceito pela App Store.
> - O iOS passou a usar Swift Package Manager, e o `Podfile` foi removido. Se algum plugin não suportar SPM, o Flutter recria o `Podfile` sozinho.
> - Ficaram para depois: R8/minify, `flutter_native_splash` e corrigir a regressão de versão (Fase 3).

### 3.1 Dependências: versão travada no lock → versão mais recente no pub.dev (15/12/2026)

| Pacote | Lock | Mais recente | Observação |
|---|---|---|---|
| Flutter / Dart | ≥ 3.35.6 | **3.50.3 / 3.14.3** | Subir a constraint para `sdk: ^3.9.0` ou mais, o que libera records, patterns e `sealed`. |
| `flutter_riverpod` | 2.6.1 | **3.5.0** | **Breaking:** `StateNotifier` foi para `legacy`. Migrar para `Notifier`/`AsyncNotifier` (seção 4). |
| `image_picker` | 0.8.9 | **1.2.4** | Breaking leve. Usa o Photo Picker do Android 13+. |
| `flutter_tts` | 3.8.5 | **4.2.5** | Major. Revisar a API de vozes. |
| `uuid` | 3.0.7 | 4.7.0 | Só é usado para nomear um arquivo temporário: dá para **remover**. |
| `flutter_dotenv` | 5.2.1 | 6.0.2 | Melhor **remover** e usar `--dart-define-from-file` (S7). |
| `cupertino_icons` | 1.0.9 | 2.0.0 | Nenhum `CupertinoIcons` é usado no código: **remover**. |
| `flutter_launcher_icons` | 0.13.1 | 0.14.4 | — |
| `dio` | 5.11.1 | 5.11.1 ✓ | Já está atualizado, mas o código usa `DioError` (obsoleto) → `DioException`. |
| `shared_preferences` | 2.5.5 | 2.5.6 | Considerar a API `SharedPreferencesAsync`. |
| `path_provider` | 2.1.5 | 2.1.6 | — |
| `http_parser` | 4.1.2 | — | É importado direto, mas **não está declarado** no `pubspec.yaml` (dependência transitiva). |
| **Adicionar** | — | `flutter_lints` 6.0.0, `flutter_secure_storage` 11.2.0, `cached_network_image` 4.1.1, `go_router` 18.2.1 (opcional) | — |

### 3.2 Android

- [ ] Remover `package="xyz.saca"` do `AndroidManifest.xml:3`. O AGP 8 usa o `namespace` do Gradle.
- [ ] Mover `MainActivity.kt` de `kotlin/com/example/saca/` para `kotlin/xyz/saca/`. Remover o `GeneratedPluginRegistrant.registerWith` manual: o embedding v2 registra os plugins sozinho e a chamada duplicada gera avisos.
- [ ] Java e Kotlin `VERSION_11` → `VERSION_17` (padrão do AGP 8.x).
- [ ] Remover `android.enableJetifier=true`, `multiDexEnabled true` (desnecessário com minSdk ≥ 21) e as dependências de teste de 2018 (`junit 4.12`, `androidx.test:runner:1.1.1`).
- [ ] `rootProject.buildDir` (obsoleto) → `layout.buildDirectory`. `org.gradle.jvmargs=-Xmx1536M` → `-Xmx4G` ou mais.
- [ ] Atualizar AGP, Kotlin e Gradle junto com o Flutter (o próprio `flutter build` avisa as versões mínimas).
- [ ] Confirmar que o `targetSdk` gerado atende à exigência **atual** do Google Play, e testar o modo edge-to-edge obrigatório do Android 15+ (`SafeArea`).
- [ ] `android:label="saca"` → `"SACA"`. Trocar o `LaunchTheme` antigo (`Theme.Black.NoTitleBar`) pela splash do Android 12+ (`flutter_native_splash`).
- [ ] Release: considerar `minifyEnabled` e `shrinkResources` (R8).

### 3.3 iOS

- [ ] `IPHONEOS_DEPLOYMENT_TARGET = 9.0` (no `project.pbxproj` e no `AppFrameworkInfo.plist`) → **13.0**, o mínimo das versões atuais do Flutter. Descomentar `platform :ios, '13.0'` no `Podfile`.
- [ ] O bundle id é `com.example.saca` no iOS e `xyz.saca` no Android: unificar (por exemplo, `xyz.saca`).
- [ ] `@UIApplicationMain` → `@main`. Migrar para o ciclo de vida com **UIScene**, que a Apple passou a exigir (o Flutter tem guia de migração).
- [ ] Regenerar o `Podfile.lock`, que foi gerado com CocoaPods 1.11.2.
- [ ] Tirar `ios/Flutter/ephemeral/` do git (é gerado automaticamente) e adicionar ao `.gitignore`.
- [ ] Permissões e ATS: veja S2 e B9.

> **Dica:** como as pastas `android/` e `ios/` vêm do template de 2020, costuma ser mais rápido rodar `flutter create --org xyz --project-name saca` numa pasta temporária e **comparar ou copiar** as pastas de plataforma do que corrigir uma por uma. Depois, reaplicar só o que é do SACA: assinatura, ícones, permissões e ids.

---

## 4. Fase 2 — Arquitetura e qualidade de código

> **Status (15/12/2026):** implementada, exceto a 4.7. `lib/` foi reorganizado em `core/`, `data/`, `state/` e `ui/`, com um cliente HTTP único (token e logout no 401), `AppException`, `AsyncNotifier` do Riverpod 3 (sem `legacy`), modelos imutáveis, abas "Prancha" e "Conta", tema Material 3 com modo escuro e código morto removido. São 33 testes, e o `flutter analyze` não aponta nenhum problema.
> - A **4.7** depende da API: a regra "editável = categoria Pessoal (id 1)" agora fica num só lugar (`ImageItem.isEditable`).
> - O `go_router` não foi adotado: com duas abas, um `IndexedStack` resolve.

### 4.1 Camada HTTP

- Usar **uma única instância de `Dio`**, criada por um provider, com:
  - um interceptor de autenticação que injeta o token e, no **401**, faz logout ou refresh;
  - timeouts (`connectTimeout`, `receiveTimeout`);
  - log das requisições só em debug.
- Remover os `HttpService()` criados em cada repositório, o `baseUrl +=` e os cabeçalhos `Authorization` repetidos em cada chamada.
- Remover o `HttpService.addToken`, que não é usado.

### 4.2 Tratamento de erros

- Hoje "sucesso" é representado por uma `String` vazia (`return ""`) e erro por uma `String` com texto. Trocar por exceções tipadas (ou um `Result` com `sealed class`) e `AsyncValue` na interface.
- Mapear `DioException` para mensagens claras: sem conexão, sessão expirada, servidor fora do ar, dados inválidos. Hoje quase tudo vira "Campo(s) inválido(s)".

### 4.3 Estado (Riverpod 3)

- `CategoryStateNotifier` → `AsyncNotifier<List<Category>>`. Com isso, o loading, o erro e o pull-to-refresh vêm de graça.
- Juntar `UserStateNotifier` e `SessionStore` num único `AuthNotifier`: login, cadastro, logout, autologin, remoção de conta e expiração lida do JWT.
- Usar `ref.watch` em tudo que deve reagir ao estado de autenticação.
- Injetar os repositórios por provider, o que permite *override* nos testes.

### 4.4 Navegação

- Trocar `routes` vazio + `onGenerateRoute` (que sempre devolve `TabsScreen`) por **`go_router`** com `redirect` baseado em autenticação, ou por um `IndexedStack` simples com troca de aba.
- O `PageView` com deslize entre Imagens, Entrar e Registrar é incomum. Considere `NavigationBar` (Material 3) com as abas "Prancha" e "Conta".

### 4.5 Modelos

- Modelos imutáveis: campos `final`, construtor `const`, `copyWith`, `==` e `hashCode`. JSON via `json_serializable` ou `freezed`, ou manual com *pattern matching* do Dart 3.
- Remover o `Session` model, que serializa um `Timer` para JSON e não é usado.
- `SignInViewModel.toJson()` envia `busy` e `remember` para a API: separar o DTO da requisição do estado da tela.

### 4.6 Código morto e duplicado

- `lib/views/categories.view.dart` (fora da navegação desde `5925b4e`) e `lib/widgets/remove_image.modal.dart` (arquivo vazio).
- Os blocos comentados em `category.notifier.dart`, `http.service.dart` e `main.dart`.
- `_showBottomSheetAsync` e `_handleLongPressAsync` estão **copiados** em `images.view.dart` e `categories.view.dart`: extrair para um widget ou serviço.
- Os assets `assets/animations/*.json` não são usados (não há dependência `lottie`). `Grafico de recursos.jpg` é empacotado no app sem ser usado.

### 4.7 Regras fixas no código

- `ApplicationConstants.categorialPessoalId = 1` (com erro de digitação) decide o que é editável. A API deveria dizer isso (por exemplo, `canEdit` ou `image.userId == usuário atual`).
- Os tamanhos de redimensionamento `110x150` estão fixos no repositório. Junto com o `maxHeight: 200` do picker, isso gera imagens pequenas e borradas em telas modernas (seção 6).

### 4.8 Convenções e estilo

- Adicionar `analysis_options.yaml` com `flutter_lints` e rodar `dart fix --apply` e `dart format`.
- Pastas e arquivos em `snake_case` (`view-models/` → `view_models/`, `image.model.dart` → `image_model.dart`).
- Remover os `new` e `this.` desnecessários e `late` em campos que podem ser `final`.

### 4.9 Tema (Material 3)

- O Material 3 é padrão desde o Flutter 3.16, e o `primarySwatch`/`ColorScheme.fromSwatch` atual é parcialmente ignorado. Usar `ColorScheme.fromSeed(seedColor: Colors.purple)`.
- `MaterialStateProperty` → `WidgetStateProperty`.
- A fonte `OpenSans` é usada no tema mas **não está no projeto**. A Quicksand tem Light e Regular nos assets que não estão declarados no `pubspec.yaml`.
- Adicionar tema escuro e respeitar `MediaQuery.textScaler`.

---

## 5. Fase 3 — Testes, CI/CD e operação

> **Status (15/12/2026):** implementada em parte.
> - **Feito:**
>   - teste do fluxo principal (`test/flows/app_flow.dart`), que roda no `flutter test` e no aparelho via `integration_test`;
>   - CI no GitHub Actions: formatação, análise, testes, APK debug e iOS sem assinatura;
>   - Dependabot para pub, Gradle e Actions;
>   - `CHANGELOG.md` e versão: a publicada nas lojas é a 0.3.0, então a regressão vinda do 1.3.5 não chegou às lojas; a próxima é a `0.4.0+42`;
>   - Sentry opcional (só com `SENTRY_DSN`, sem dados pessoais);
>   - README atualizado.
>   São 35 testes.
> - **Pendente:**
>   - deploy automático com a assinatura vinda de secrets do CI;
>   - o fluxo de teste ainda não cobre "adicionar imagem", que depende da câmera e da galeria.

| Item | O quê | Esforço |
|---|---|---|
| Testes unitários | Repositórios com Dio mockado (`http_mock_adapter` ou `mocktail`). Notifiers com `ProviderContainer` e overrides (login, logout, expiração, erros). | M |
| Testes de widget | Login (validação, erro, sucesso), grade (loading, erro, vazia, toque → TTS mockado). Apagar o teste do contador. | M |
| Teste de integração | `integration_test`: abrir → login → adicionar imagem → falar → sair. | M |
| CI (GitHub Actions) | Em cada PR: `flutter analyze`, `dart format --set-exit-if-changed`, `flutter test`. Build de APK/AAB e iOS sem assinatura. | P |
| Ambientes | Flavors dev/prod ou `--dart-define-from-file`, em vez de escolher pelo `kReleaseMode`. | P |
| Versionamento | Adotar SemVer, `CHANGELOG.md` e tags de release. ~~Corrigir a regressão 1.3.5 → 0.3.0~~: a publicada é a 0.3.0, então segue a partir dela. | P |
| Deploy | `fastlane` ou Codemagic para a Play Store e a App Store, com a assinatura vinda de secrets do CI. | M |
| Monitoramento | Sentry ou Firebase Crashlytics, para saber dos travamentos (como B3 e B4) sem depender de relato. | P |
| Manutenção contínua | Dependabot ou Renovate para `pub`, Gradle e GitHub Actions, para **não acumular outro hiato de anos**. | P |
| README | O que é o SACA, como rodar, variáveis de ambiente, endpoints da API, screenshots (já existem em `assets/images/screenshots/`). | P |

---

## 6. Fase 4 — Produto, experiência e acessibilidade

Ordenado pelo impacto para quem usa uma prancha de CAA.

> **Status (15/12/2026):** implementada no que não depende da API. São 61 testes, incluindo os cenários do checklist de aparelho simulados (`test/device_scenarios_test.dart`) e as verificações automáticas de acessibilidade do Flutter (alvos de toque, rótulos e contraste, nos temas claro e escuro).
> - **Feito:**
>   - 1: offline primeiro, com cópia em disco dos dados e das imagens (`cached_network_image`) e atualização em segundo plano;
>   - 2: esqueleto ao carregar, erro com "Tentar novamente" e estado vazio;
>   - 3: `Semantics` em cada imagem, grade por largura com tamanho ajustável, rótulo com contraste do tema e vibração;
>   - 4: modo edição com botão próprio e "Desfazer";
>   - 5: PIN do cuidador, que protege o modo edição, os Ajustes e a Conta;
>   - 6: filtro por categoria (só o filtro);
>   - 7: faixa de frase;
>   - 8: voz, velocidade e tom, com "Testar voz";
>   - 10: validação de e-mail e botão de mostrar ou ocultar a senha;
>   - 12: link da política de privacidade (`PRIVACY_POLICY_URL`).
> - **Depende da API:**
>   - criar e reordenar categorias, favoritos e mais usadas;
>   - recuperação de senha;
>   - áudio gravado por imagem;
>   - 9: imagens maiores, porque o app pede ao servidor que redimensione para 110x150, o que fica borrado no tamanho "Grande". Subir esse tamanho é uma decisão de armazenamento da API.
> - **Não feito:**
>   - 11: centralizar os textos com `intl`, que só se paga quando houver outro idioma;
>   - recorte de imagem (`image_cropper`);
>   - preencher o Data Safety e os rótulos de privacidade nas lojas, que se faz no console de cada loja.

1. **Funcionar offline (G).** Uma prancha de comunicação não pode depender de internet. Guardar categorias e imagens localmente (`cached_network_image` e um cache local como `drift`, `isar` ou um JSON em disco) e sincronizar quando houver rede.
2. **Estados de tela (P).** Loading (skeleton), erro com "Tentar novamente" e estado vazio ("Nenhuma imagem ainda — toque em + para adicionar").
3. **Acessibilidade (M).**
   - Dar a cada imagem um `Semantics(label: nome, button: true)`, para funcionar com TalkBack e VoiceOver.
   - Alvos de toque grandes e suporte a fonte ampliada.
   - Melhor contraste do rótulo sobre a imagem.
   - Opção de tamanho da grade (2 a 6 colunas, com `SliverGridDelegateWithMaxCrossAxisExtent`, o que também resolve tablets e modo paisagem).
   - Feedback visual e tátil ao tocar.
4. **Gestos visíveis (P).** Hoje editar (toque duplo) e remover (toque longo) são invisíveis. Criar um "modo edição" com botão próprio, menu de contexto e "Desfazer" depois de remover.
5. **Modo cuidador ou PIN (M).** Separar o "modo uso" (só fala) do "modo edição", protegido por PIN, para evitar que a criança apague ou altere imagens sem querer.
6. **Categorias de volta (M).** A tela existe mas foi desligada em `5925b4e`. Usar filtro por chips ou abas, permitir que o usuário crie categorias e reordene (arrastar e soltar), e ter favoritos e mais usadas.
7. **Faixa de frase (M).** Recurso clássico de CAA: tocar em várias imagens monta uma frase ("eu" + "quero" + "água") e um botão fala a frase inteira.
8. **Configurações de voz (P).** Escolher a voz, a velocidade e o tom, com um botão para testar. Opcional: gravar o próprio áudio para cada imagem.
9. **Qualidade das imagens (P).** Recortar (`image_cropper`), capturar em resolução maior e comprimir no cliente, em vez de `maxHeight: 200` mais o redimensionamento para 110x150 no servidor.
10. **Conta (M).**
    - Recuperação de senha (B16).
    - Validação de formato de e-mail.
    - Botão de mostrar e ocultar senha.
    - Regras de senha iguais às do backend.
    - Mensagens de erro claras.
11. **Textos (P).** As strings estão espalhadas pelo código. Centralizar com `flutter_localizations`/`intl`, mesmo que o app continue só em pt-BR.
12. **LGPD e lojas (P).** Ter a política de privacidade acessível no app e preencher o Data Safety da Play Store e os rótulos de privacidade da App Store. A remoção de conta, exigida pelas lojas, já existe (corrigir B11).

---

## 7. Backend / API (em `api/`, no mesmo monorepo)

Para conferir ou ajustar no servidor:

- [x] Ignorar `roles` vindo do cadastro (S4). Feito no saca#16: o `SignUpRequest` não tem mais `Roles`, e todo cadastro recebe só a role User. O app ainda envia o campo, que pode sair.
- [ ] Usar um certificado TLS válido, para o app não precisar desligar a verificação (S1).
- [x] Devolver a validade do token (`expiresIn`) e, de preferência, um refresh token (B2). Feito no saca#16: `tokenExpiresAt`, `refreshToken` e `POST /v0/auth/refresh`, já usados pelo app.
- [ ] Devolver `canEdit` por imagem ou categoria, em vez de o app fixar a categoria `1` (4.7).
- [ ] Ter um endpoint de recuperação de senha (B16).
- [x] Manter um formato de erro padronizado (feito no saca#16). Já é usado `detail` (ProblemDetails, RFC 7807): manter isso em todos os endpoints.
- [ ] Responder com `ETag` ou `Last-Modified` para o cache e o modo offline (seção 6, item 1).

---

## 8. Ordem sugerida

| Etapa | Conteúdo | Resultado |
|---|---|---|
| **1. Estabilizar** | Fase 0 completa (S1–S7, B1–B17), com um PR por tema | App seguro, sem travamentos conhecidos e com sessão correta |
| **2. Atualizar** | Fase 1. Recriar as pastas de plataforma, subir o Flutter para 3.50 e as dependências. A migração para Riverpod 3 vai junto com a 4.3, já que é breaking de qualquer jeito. | Compila no toolchain atual e atende às exigências das lojas |
| **3. Organizar** | Fase 2 (HTTP, erros, estado, navegação, limpeza) e Fase 3 em paralelo (lint, testes, CI) | Base que aceita mudanças sem medo |
| **4. Evoluir** | Fase 4 por prioridade: offline → estados de tela → acessibilidade → gestos e modo edição → restante | Melhor app para quem depende dele para se comunicar |

### Ganhos rápidos (cada um leva menos de 1 hora)

S1, S2, S5, S6, B4, B7, B9, B13, remover o código morto, adicionar `flutter_lints` e trocar o teste do contador por um teste real mínimo.
