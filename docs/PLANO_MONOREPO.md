# Plano: unificar a API e o app num monorepo

> **Quando executar:** depois do merge de t4zo/saca#16 (API) e de t4zo/saca-ft#5 (app). Mover os arquivos com esses PRs abertos só geraria conflito.
>
> **Ensaio:** os passos abaixo foram ensaiados em 16/12/2026, numa cópia local, sobre os heads dos dois PRs (`d3853e3` na API e `ba349e6` no app). O que foi e o que não foi verificado está no fim do documento.

## Decisões

| Tema | Decisão |
|---|---|
| Repositório | O `t4zo/saca` vira o monorepo e mantém o CI/CD, a imagem `ghcr.io/t4zo/saca`, o deploy no Dokploy, o environment `production` e o secret `DOKPLOY_WEBHOOK_URL`. **Não renomear o repositório:** o nome da imagem vem de `github.repository`. |
| Estrutura | `api/` e `app/`, cada pasta com o próprio `.gitignore`, `.vscode`, README e ferramentas. |
| Histórico | Preservado dos dois lados. A API muda de pasta com `git mv`, sem reescrever o `main` público. O app tem o histórico reescrito para `app/` numa cópia descartável e entra com um merge. |
| CI | Um workflow para cada pasta (`api.yml` e `app.yml`), cada um disparado só por mudanças na própria pasta. |
| Visibilidade | **Pendente.** A recomendação é deixar público (seção 5). |
| O `t4zo/saca-ft` | Arquivado e privado, com um aviso no README apontando para o monorepo. |

## Estrutura final

```
saca/
├── .github/
│   ├── dependabot.yml        # NuGet, Docker, pub, Gradle e Actions
│   └── workflows/
│       ├── api.yml           # era o ci-cd.yml: testes, imagem e deploy
│       └── app.yml           # era o ci.yml do app: análise, testes e builds
├── api/                      # tudo o que hoje está na raiz do saca
│   ├── src/  tests/  SACA.sln  Dockerfile  docker-compose.yaml
│   ├── global.json  Directory.Build.props  Directory.Packages.props
│   └── .editorconfig  .gitignore  .dockerignore  .env.example  .vscode/  README.md
├── app/                      # tudo o que hoje está no saca-ft
│   ├── lib/  test/  integration_test/  android/  ios/  assets/  docs/
│   └── pubspec.yaml  .gitignore  .env.example  .vscode/  README.md  CHANGELOG.md
├── CLAUDE.md
└── README.md
```

**Por que mover a API para `api/` em vez de deixá-la na raiz:**

- **O `.gitignore` da API ignoraria arquivos do app.** O padrão `[Dd]ebug/` pega `app/android/app/src/debug/AndroidManifest.xml`, o manifest que libera HTTP só no debug. Isso foi conferido no ensaio. Outros padrões da API (`build/`, `x86/`, `x64/`, `[Rr]elease/`) também valem para qualquer pasta.
- **O `.editorconfig` da API tem `root=true`** e regras para JSON e XML, que passariam a valer para os arquivos do app.
- `src/` e `tests/` na raiz, ao lado de `app/`, não deixam claro de quem são.

Nenhum arquivo dentro de `api/` precisa mudar. O `Dockerfile`, o `docker-compose.yaml`, a solução e os projetos de teste usam caminhos relativos à própria pasta.

## 0. Antes de começar

- [ ] Fazer o merge do saca#16 e conferir o deploy: o `/health` deve mostrar o SHA do merge.
- [ ] Fazer o merge do saca-ft#5.
- [ ] Fechar os outros PRs do saca-ft:
  - **#2** (TTS e migração do iOS) e **#4** (`DioError` e `MaterialStateProperty`) foram superados pelo #5: ele já configura o TTS em pt-BR, regenerou o iOS e não usa mais nenhuma das duas APIs obsoletas.
  - **#3** (suporte a macOS): o #5 não tem a pasta `macos/`. Se ainda fizer sentido, refazer depois no monorepo com `flutter create --platforms=macos .` dentro de `app/`.
- [ ] Não abrir PRs novos em nenhum dos dois repositórios até o fim da migração.
- [ ] Decidir a visibilidade (seção 5).

## 1. Migração

Requer o `git-filter-repo` (`pip install git-filter-repo`). Rodar numa pasta de trabalho vazia:

```bash
# 1) Cópia descartável do app, com o histórico reescrito para app/.
#    O filter-repo remove o remote origin da cópia, então nada é enviado ao saca-ft.
git clone https://github.com/t4zo/saca-ft saca-ft-import
git -C saca-ft-import filter-repo --to-subdirectory-filter app
```

```bash
# 2) Branch da migração no saca, com a API movida para api/
git clone https://github.com/t4zo/saca
cd saca
git switch -c chore/monorepo
mkdir api
for p in $(git ls-tree --name-only HEAD); do [ "$p" = .github ] || git mv "$p" api/; done
git commit -m "Move a API para api/"
```

```bash
# 3) Importa o app com o histórico
git remote add app-import ../saca-ft-import
git fetch app-import main
git merge --allow-unrelated-histories app-import/main -m "Importa o app (t4zo/saca-ft) em app/"
git remote remove app-import
```

```bash
# 4) CI e Dependabot na raiz (o GitHub só lê o .github da raiz)
git mv .github/workflows/ci-cd.yml .github/workflows/api.yml
git mv app/.github/workflows/ci.yml .github/workflows/app.yml
git rm app/.github/dependabot.yml
```

Depois, aplicar as mudanças das seções 2, 3 e 4, cada grupo num commit, e abrir o PR.

> **Ao fazer o merge do PR, use "Create a merge commit".** Com "Squash and merge", o histórico do app vira um commit só. Com "Rebase and merge", os commits do app são reescritos. As duas opções estão habilitadas no repositório hoje.

No ensaio, o PR ficou com 299 arquivos e 69 commits. O histórico foi preservado: `git log --follow` mostra 21 commits em `app/lib/main.dart` e 39 em `api/src/Program.cs`, e o `git blame` acompanha a mudança de pasta.

## 2. CI

Os dois workflows foram ajustados no ensaio e passaram no `actionlint` 1.7.12.

### `api.yml` (era o `ci-cd.yml`)

- **`paths`:** só roda com mudanças em `api/**` ou no próprio workflow.
- **`concurrency`:** o grupo vale para o repositório inteiro. Com o nome atual (`ci-${{ github.ref }}`) nos dois workflows, um cancelaria o outro, e no `main` um push do app podia tirar da fila um deploy pendente da API. Por isso o grupo passa a incluir `github.workflow`.
- **`working-directory: api`** só no job `test`. O job `deploy` não faz checkout, e um `working-directory` em nível de workflow faria o passo dele falhar por falta da pasta.
- **Docker:** `context: api` e `file: api/Dockerfile`. O `.dockerignore` vai junto para `api/`.
- **`workflow_dispatch`:** rodar o workflow à mão no `main` refaz a imagem e o deploy. Por isso as condições passam de `github.event_name == 'push'` para `github.ref == 'refs/heads/main'`. Num PR, o ref é `refs/pull/N/merge`, então continua sem login, push nem deploy.

```diff
--- .github/workflows/ci-cd.yml
+++ .github/workflows/api.yml
@@ -1,16 +1,22 @@
-name: CI/CD
+name: API
 
 on:
   push:
     branches: [main]
+    paths: ['api/**', '.github/workflows/api.yml']
   pull_request:
     branches: [main]
+    paths: ['api/**', '.github/workflows/api.yml']
+  # Rodar à mão (Actions → API → Run workflow): no main, refaz o deploy
+  workflow_dispatch:
 
 permissions:
   contents: read
 
 concurrency:
-  group: ci-${{ github.ref }}
+  # O grupo vale para o repositório inteiro: o nome do workflow evita que
+  # API e app cancelem a execução um do outro
+  group: ${{ github.workflow }}-${{ github.ref }}
   cancel-in-progress: ${{ github.event_name == 'pull_request' }}
 
 env:
@@ -22,6 +28,9 @@
     name: Testes
     runs-on: ubuntu-24.04
     timeout-minutes: 20
+    defaults:
+      run:
+        working-directory: api
     steps:
       - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
         with:
@@ -29,13 +38,13 @@
 
       - uses: actions/setup-dotnet@0f4a354dd5547a28c70b7853dbd95d5b67886e73 # v6.1.0
         with:
-          global-json-file: global.json
+          global-json-file: api/global.json
 
       - name: Cache NuGet
         uses: actions/cache@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0
         with:
           path: ~/.nuget/packages
-          key: nuget-${{ runner.os }}-${{ hashFiles('**/*.csproj', 'Directory.Packages.props') }}
+          key: nuget-${{ runner.os }}-${{ hashFiles('api/**/*.csproj', 'api/Directory.Packages.props') }}
           restore-keys: nuget-${{ runner.os }}-
 
       - run: dotnet restore SACA.sln
@@ -66,7 +75,7 @@
       - uses: docker/setup-buildx-action@f87e5991a6d7451dcb8d9637bfbc97413f497069 # v4.4.1
 
       - name: Login no GHCR
-        if: github.event_name == 'push'
+        if: github.ref == 'refs/heads/main'
         uses: docker/login-action@8aa5831fb8d48d8f76594c7ddde61ae58019f550 # v4.8.0
         with:
           registry: ghcr.io
@@ -81,12 +90,13 @@
             type=sha
             type=raw,value=latest,enable=${{ github.ref == 'refs/heads/main' }}
 
-      - name: Build${{ github.event_name == 'push' && ' e push' || '' }}
+      - name: Build${{ github.ref == 'refs/heads/main' && ' e push' || '' }}
         uses: docker/build-push-action@c3c9e263c25d99ce0380d002d59b67737d91b0dc # v7.4.0
         with:
-          context: .
+          context: api
+          file: api/Dockerfile
           platforms: linux/amd64
-          push: ${{ github.event_name == 'push' }}
+          push: ${{ github.ref == 'refs/heads/main' }}
           tags: ${{ steps.meta.outputs.tags }}
           labels: ${{ steps.meta.outputs.labels }}
           build-args: APP_VERSION=${{ github.sha }}
@@ -98,7 +108,8 @@
   deploy:
     name: Deploy (Dokploy)
     needs: image
-    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
+    # Num PR o ref é refs/pull/N/merge: só push ou execução manual no main
+    if: github.ref == 'refs/heads/main'
     runs-on: ubuntu-24.04
     timeout-minutes: 10
     environment:
```

### `app.yml` (era o `ci.yml` do app)

- **`paths`:** só roda com mudanças em `app/**` ou no próprio workflow.
- **`concurrency`:** mesma correção do `api.yml`.
- **`working-directory: app`** em nível de workflow: todos os jobs fazem checkout. Os `uses:` não seguem o `working-directory`, por isso o caminho do APK no `upload-artifact` ganha o prefixo `app/`.

```diff
--- .github/workflows/ci.yml
+++ .github/workflows/app.yml
@@ -1,19 +1,25 @@
-name: CI
+name: App
 
 on:
   pull_request:
+    paths: ['app/**', '.github/workflows/app.yml']
   push:
     branches: [main]
+    paths: ['app/**', '.github/workflows/app.yml']
   workflow_dispatch:
 
 concurrency:
-  group: ci-${{ github.ref }}
+  group: ${{ github.workflow }}-${{ github.ref }}
   # Num PR, um commit novo cancela o anterior. No main, cada commit roda até o fim.
   cancel-in-progress: ${{ github.event_name == 'pull_request' }}
 
 permissions:
   contents: read
 
+defaults:
+  run:
+    working-directory: app
+
 env:
   FLUTTER_VERSION: 3.50.3
   # Endereço fictício: os builds do CI só precisam compilar, não falar com a API.
@@ -60,10 +66,10 @@
       - uses: actions/upload-artifact@v7
         with:
           name: saca-debug-apk
-          path: build/app/outputs/flutter-apk/app-debug.apk
+          path: app/build/app/outputs/flutter-apk/app-debug.apk
           retention-days: 7
 
-  # Só no main ou manualmente (Actions → CI → Run workflow): as máquinas macOS
+  # Só no main ou manualmente (Actions → App → Run workflow): as máquinas macOS
   # do GitHub às vezes ficam sem vaga, e isso não deve travar os PRs.
   ios:
     name: Build iOS (sem assinatura)
```

### Limites do filtro de pastas

- **Até 3.000 arquivos:** o GitHub avalia os `paths` só nos primeiros 3.000 arquivos do diff, e um push com mais de 1.000 commits sempre dispara o workflow. O PR da migração (299 arquivos e 69 commits) roda os dois workflows. Depois do merge, a API passa por um novo deploy, com o mesmo código: isso testa o pipeline novo de ponta a ponta.
- **Checks obrigatórios:** hoje o `main` não tem proteção de branch. Se um dia tiver, não marque como obrigatórios os checks desses workflows. Um workflow que o filtro pula deixa o check "Pending", e o PR fica bloqueado. Se precisar de um check obrigatório, use um job agregador que sempre roda.
- **Dokploy:** nada muda. O nome da imagem, o webhook e o environment continuam os mesmos.

## 3. Dependabot

Um arquivo só na raiz, juntando os dois atuais com os diretórios novos. Os grupos e o `ignore` do FluentAssertions continuam como estão.

```yaml
version: 2
updates:
  # Workflows de .github/workflows (API e app)
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly

  # ---- API ----
  # Pacotes NuGet (versões centralizadas em api/Directory.Packages.props)
  - package-ecosystem: nuget
    directory: /api
    schedule:
      interval: weekly
    open-pull-requests-limit: 5
    groups:
      microsoft:
        patterns: ["Microsoft.*", "System.*"]
        update-types: ["minor", "patch"]
      opentelemetry:
        patterns: ["OpenTelemetry*"]
      testes:
        patterns: ["xunit*", "coverlet*", "Testcontainers*", "Respawn", "NSubstitute", "AutoFixture*", "Bogus", "Microsoft.NET.Test.Sdk"]
      demais:
        patterns: ["*"]
        update-types: ["minor", "patch"]
    ignore:
      # A partir da 8.x o FluentAssertions exige licença comercial
      - dependency-name: FluentAssertions
        versions: [">= 8.0.0"]

  # Imagens base do api/Dockerfile
  - package-ecosystem: docker
    directory: /api
    schedule:
      interval: weekly

  # ---- App ----
  - package-ecosystem: pub
    directory: /app
    schedule:
      interval: weekly
    open-pull-requests-limit: 5
    groups:
      pub-minor:
        update-types: [minor, patch]

  - package-ecosystem: gradle
    directory: /app/android
    schedule:
      interval: monthly
    open-pull-requests-limit: 3
```

## 4. Raiz e documentação

### `README.md` (novo, na raiz)

```markdown
# SACA

Prancha de Comunicação Alternativa e Aumentativa (CAA): o app mostra uma grade de imagens e fala o nome de cada uma.

| Pasta | O que é | Tecnologia | Como rodar |
|---|---|---|---|
| `api/` | API REST | .NET 10, PostgreSQL e S3 | [api/README.md](api/README.md) |
| `app/` | App Android e iOS | Flutter 3.50 | [app/README.md](app/README.md) |

O CI tem um workflow por pasta: `.github/workflows/api.yml` (testes, imagem e deploy) e `.github/workflows/app.yml` (análise, testes e builds). Cada um só roda com mudanças na própria pasta.
```

### `CLAUDE.md` (novo, na raiz)

Serve para uma sessão do Claude ver os dois lados e as regras do contrato.

```markdown
# SACA (monorepo)

- `api/`: API .NET 10 (ASP.NET Core, EF Core, PostgreSQL e S3). A partir de `api/`: `dotnet build SACA.sln` e `dotnet test SACA.sln` (os testes de integração usam Docker, via Testcontainers).
- `app/`: app Flutter 3.50 para Android e iOS. A partir de `app/`: `flutter pub get`, `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze` e `flutter test`.

## Contrato entre a API e o app

- Versões antigas do app continuam instaladas nos aparelhos. A API precisa continuar compatível com elas: campos e rotas novos são aditivos, e nada é removido enquanto uma versão publicada depender disso.
- Uma mudança que envolve os dois lados vai num PR só, com os testes dos dois.
- A API vai ao ar no merge (deploy automático). O app só depois, quando a versão nova for publicada nas lojas.
```

### Ajustes nos documentos que vieram dos dois repositórios

- `api/README.md`, seção Deploy: `.github/workflows/ci-cd.yml` passa a ser `.github/workflows/api.yml`. Avisar que os comandos rodam a partir de `api/`.
- `app/README.md`, seção "CI e manutenção":
  - `.github/workflows/ci.yml` passa a ser `.github/workflows/app.yml`.
  - "Actions → CI" passa a ser "Actions → App".
  - Avisar que os comandos rodam a partir de `app/`.
- `app/docs/PLANO_DE_MELHORIAS.md`, seção 7 ("Backend / API (fora deste repositório)"):
  - A API agora fica em `api/`.
  - "Ignorar `roles` vindo do cadastro" já está feito: o saca#16 tirou `Roles` do `SignUpRequest`, e todo cadastro recebe só a role User.
  - O envio de `roles: ['User']` pelo app pode sair num PR seguinte, sem misturar com a migração.
- **VS Code:** cada pasta mantém o próprio `.vscode`. Abra `api/` ou `app/` como pasta, ou crie um `saca.code-workspace` com as duas (opcional).
- **Ambiente de nuvem do Claude Code:** para uma sessão rodar os testes dos dois lados, o ambiente precisa do SDK do .NET 10 e do Flutter 3.50.3 (e do JDK 17 para o build Android), instalados pelo setup script do ambiente.

## 5. Visibilidade

Hoje o `saca` é público e o `saca-ft` é privado. O monorepo precisa ter uma visibilidade só.

| | Público (recomendado) | Privado |
|---|---|---|
| GitHub Actions | Runners padrão gratuitos, inclusive o macOS do build iOS | Minutos contam na cota do plano. O macOS consome a cota com multiplicador. |
| Código do app | Fica visível | Continua fechado |
| API | Continua como hoje | Passa a consumir minutos. Confira se o Dokploy continua conseguindo puxar a imagem do GHCR. |

Conferido no histórico do app em 16/12/2026, para o caso público:

- **Segredos:** não há chaves, keystore, `key.properties`, `.env` real, `google-services.json` nem senhas reais. Só aparecem dados de teste e o `.env.example`. A assinatura e o `SENTRY_DSN` ficam fora do git.
- **Servidores antigos:** o histórico tem endereços de servidores antigos (IPs públicos e um host da AWS) que não aparecem no histórico da API. Confirme que estão desativados. Para listar:

  ```bash
  git -C saca-ft-import log -p | grep -oE 'https?://[0-9.]+(:[0-9]+)?|ec2-[a-z0-9.-]+' | sort -u
  ```
- **E-mails dos commits:** são os mesmos que já estão no histórico público da API, mais um com erro de digitação.
- **Licença:** nenhum dos dois repositórios tem `LICENSE`. Público e sem licença, o código fica visível, mas ninguém tem permissão de reutilizá-lo. Decida se quer adicionar uma.

## 6. Depois do merge

- [ ] O workflow **API** passou, e o `/health` mostra o SHA do merge.
- [ ] O workflow **App** passou, inclusive o build iOS, que roda nos pushes para o `main`.
- [ ] **Arquivos locais fora do git:** copiar para `app/` no clone novo o `android/key.properties`, o arquivo da keystore, o `.env.development` e o `.env.production`. O `.env` da API vai para `api/`.
- [ ] **saca-ft:** atualizar o README com "Movido para t4zo/saca, pasta `app/`". Depois, arquivar o repositório (Settings → Archive), mantendo-o privado.
- [ ] **Tags (sugestão):** marcar as versões publicadas nas lojas como `app-v0.4.0`. A API continua identificada pelo SHA no `/health`.

## 7. Depois, com o monorepo no lugar

- **Contrato versionado:** gravar o documento OpenAPI (`/swagger/v0/swagger.json`) em `api/openapi/v0.json`, com um teste que falha se a API mudar sem atualizar o arquivo. Toda mudança de contrato passa a aparecer no diff do PR. Mais tarde, dá para gerar o cliente Dart a partir dele.
- **Pendências do app que dependem da API:** `canEdit`, recuperação de senha, criar e reordenar categorias, áudio por imagem e imagens maiores que 110x150. Cada uma passa a ser um PR só.

## O que o ensaio verificou

**Verificado:**

- Reescrita do histórico do app para `app/` e importação com `--allow-unrelated-histories`, sem conflitos.
- `git mv` da API para `api/`, com `git log --follow` e `git blame` funcionando nas duas pastas.
- O `.gitignore` da API, se ficasse na raiz, ignoraria `app/android/app/src/debug/AndroidManifest.xml`. Em `api/`, não ignora.
- `api.yml` e `app.yml` passam no `actionlint`. O `dependabot.yml` é um YAML válido.
- Tamanho do PR da migração (299 arquivos e 69 commits), abaixo dos limites do filtro de pastas.

**Não verificado:**

- `dotnet build`, `flutter test` e o build da imagem Docker não rodaram no ensaio: não havia SDKs no ambiente. Os caminhos dentro de cada pasta não mudam, e o próprio PR da migração vai rodar os dois CIs.
- Os workflows não rodaram no GitHub. Isso também acontece no PR da migração.
