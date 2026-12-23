# Plano: unificar a API e o app num monorepo

> **Executado em 17/12/2026** no branch `chore/monorepo`, empilhado sobre os dois PRs ainda abertos: a API parte do head de t4zo/saca#16 (`d3853e3`), e o app foi importado do head de t4zo/saca-ft#5 (`ba349e6`). Para mergear, siga a seção "Ordem do merge" abaixo.
>
> **Plano original:** executar depois do merge dos dois PRs.
>
> **Ensaio:** os passos abaixo foram ensaiados em 16/12/2026, numa cópia local, sobre os heads dos dois PRs (`d3853e3` na API e `ba349e6` no app). O que foi e o que não foi verificado está no fim do documento.

## Decisões

| Tema | Decisão |
|---|---|
| Repositório | O `t4zo/saca` vira o monorepo e mantém o CI/CD, a imagem `ghcr.io/t4zo/saca`, o deploy no Dokploy, o environment `production` e o secret `DOKPLOY_WEBHOOK_URL`. **Não renomear o repositório:** o nome da imagem vem de `github.repository`. |
| Estrutura | `api/` e `app/`, cada pasta com o próprio `.gitignore`, `.vscode`, README e ferramentas. |
| Histórico | Preservado dos dois lados. A API muda de pasta com `git mv`, sem reescrever o `main` público. O app tem o histórico reescrito para `app/` numa cópia descartável e entra com um merge. |
| CI | Um workflow para cada pasta (`api.yml` e `app.yml`), cada um disparado só por mudanças na própria pasta. |
| Visibilidade | **Público** (decidido em 16/12/2026). O histórico do app entra sem os endereços de servidores antigos, e a fonte Quicksand ganha o texto da licença OFL (seção 5). |
| Licença | **Apache-2.0** (decidida em 16/12/2026) para a API e o app, num `LICENSE` na raiz. A fonte Quicksand continua com a OFL (seção 5). |
| O `t4zo/saca-ft` | Arquivado e privado, com um aviso no README apontando para o monorepo. |

## Ordem do merge (execução de 17/12/2026)

O `chore/monorepo` foi feito sobre os PRs ainda abertos. Por isso a ordem importa:

1. **saca#16: merge com "Create a merge commit"**, nunca com squash. O `chore/monorepo` contém os commits originais do #16. Com um squash, o `main` ganharia arquivos novos na raiz (`global.json`, `Directory.Packages.props` etc.), e o branch da migração ganharia os mesmos arquivos em `api/`. Na simulação de 17/12/2026, o merge da migração depois de um squash do #16 deu 88 conflitos e deixou os arquivos da API duplicados na raiz. Com merge commit, o merge foi limpo, e a árvore final ficou igual à do `chore/monorepo`. Depois do merge, confira o deploy: o `/health` deve mostrar o SHA do merge.
   - **Alternativa:** mergear direto o PR da migração, que já contém o #16. O GitHub marca o #16 como mergeado sozinho. A desvantagem é que as duas mudanças vão ao ar no mesmo deploy.
2. **saca-ft#5: não adicionar commits.** O app foi importado do head `ba349e6`. Se o #5 mudar, refaça o branch a partir do passo 1 da seção 1. Como o app passa a viver no monorepo, o merge do #5 no `saca-ft` não muda nada aqui. Feche os PRs do `saca-ft` ao arquivá-lo (seção 6).
3. **PR do `chore/monorepo` para o `main`: merge com "Create a merge commit"** (seção 1).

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
│   ├── assets/fonts/OFL.txt  # novo: licença da fonte Quicksand
│   └── pubspec.yaml  .gitignore  .env.example  .vscode/  README.md  CHANGELOG.md
├── CLAUDE.md
├── LICENSE                   # Apache-2.0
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

## 1. Migração

> **O histórico do app fica público no primeiro push do branch `chore/monorepo`, não no merge.** O `saca` é público, e qualquer branch enviado a ele também é. Por isso a remoção dos endereços (passo 1) precisa estar conferida antes do push.

Requer o `git-filter-repo` (`pip install git-filter-repo`). Rodar numa pasta de trabalho vazia:

```bash
# 1a) Cópia descartável do app
git clone https://github.com/t4zo/saca-ft saca-ft-import

# 1b) Lista os endereços de servidores antigos (IPs públicos e hosts da AWS)
#     que aparecem no histórico. Ficam fora do repositório, em enderecos.txt.
git -C saca-ft-import log -p --all \
  | grep -oE '([0-9]{1,3}\.){3}[0-9]{1,3}|ec2-[0-9-]+\.compute-1\.amazonaws\.com' \
  | grep -vE '^(0\.|10\.|127\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' \
  | sort -u > enderecos.txt
cat enderecos.txt   # conferir: no ensaio, foram 3 (dois IPs e um host da AWS)
```

```bash
# 1c) Reescreve o histórico para app/, troca cada endereço da lista por
#     ***REMOVED*** e tira do histórico as animações Lottie sem uso (seção 5).
#     O caminho ../enderecos.txt é relativo a saca-ft-import. O --path usa o
#     caminho já com app/, porque o filtro de caminhos vem depois da mudança de pasta.
#     O filter-repo remove o remote origin da cópia, então nada é enviado ao saca-ft.
git -C saca-ft-import filter-repo --to-subdirectory-filter app --replace-text ../enderecos.txt \
  --invert-paths --path app/assets/animations/

# 1d) Confere: todas as contagens devem ser 0
while read -r a; do git -C saca-ft-import log -p --all | grep -cF "$a"; done < enderecos.txt
git -C saca-ft-import grep -l 'REMOVED' main -- . | wc -l
git -C saca-ft-import log --all --format= --name-only | grep -c 'assets/animations'
```

A segunda contagem confere que nenhum arquivo atual do app mudou: os endereços só aparecem em versões antigas.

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

```bash
# 5) Licença do projeto (Apache-2.0), licença da fonte Quicksand e este plano,
#    que estão prontos no branch claude/busy-carson-6gzm77 (seção 5)
git checkout origin/claude/busy-carson-6gzm77 -- LICENSE app/assets/fonts/OFL.txt docs/PLANO_MONOREPO.md
git commit -m "Licença Apache-2.0, licença OFL da fonte Quicksand e plano do monorepo"
```

Depois, aplicar as mudanças das seções 2, 3 e 4, cada grupo num commit. Só então fazer o push do branch e abrir o PR.

> **Ao fazer o merge do PR, use "Create a merge commit".** Com "Squash and merge", o histórico do app vira um commit só. Com "Rebase and merge", os commits do app são reescritos. As duas opções estão habilitadas no repositório hoje.

No ensaio, o PR ficou com cerca de 300 arquivos e 70 commits. O histórico foi preservado: `git log --follow` mostra 21 commits em `app/lib/main.dart` e 39 em `api/src/Program.cs`, e o `git blame` acompanha a mudança de pasta.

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

- **Até 3.000 arquivos:** o GitHub avalia os `paths` só nos primeiros 3.000 arquivos do diff, e um push com mais de 1.000 commits sempre dispara o workflow. O PR da migração (cerca de 300 arquivos e 70 commits) roda os dois workflows. Depois do merge, a API passa por um novo deploy, com o mesmo código: isso testa o pipeline novo de ponta a ponta.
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

## Licença

[Apache-2.0](LICENSE). A licença não autoriza o uso do nome "SACA" nem do logo. A fonte Quicksand é distribuída sob a [SIL Open Font License 1.1](app/assets/fonts/OFL.txt).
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

**Decisão (16/12/2026): público.** O `saca` já é público, então nada muda nas configurações do repositório. O que muda é que o código e o histórico do app passam a ficar visíveis.

**Por quê:**

- **O que importa proteger já está público.** A API, com autenticação, tokens, S3 e deploy, é pública. O app é um cliente dela, e o binário dele já está nas lojas.
- **O CI sai de graça.** Em repositório público, os runners padrão do GitHub Actions são gratuitos, inclusive o macOS do build iOS. Num repositório privado, os minutos contariam na cota do plano, e o macOS com multiplicador.
- **O deploy continua como hoje.**
- **Num app de CAA, o código aberto permite conferir como os dados são tratados.**

**Conferido no histórico do app em 16/12/2026:**

- **Segredos:** não há chaves, keystore, `key.properties`, `.env` real, `google-services.json` nem senhas reais. Só aparecem dados de teste e o `.env.example`. A assinatura e o `SENTRY_DSN` ficam fora do git.
- **Servidores antigos:** o histórico tem 3 endereços de servidores antigos (dois IPs públicos e um host da AWS) que não aparecem no histórico da API. Eles saem na própria reescrita do histórico (passo 1 da seção 1), trocados por `***REMOVED***`.
- **E-mails dos commits:** são os mesmos que já estão no histórico público da API, mais um com erro de digitação.

**Arquivos de terceiros no app:**

- **Fonte Quicksand (licença OFL 1.1):** a OFL exige que a licença acompanhe a fonte. Os arquivos `.ttf` do app trazem o copyright, mas o campo da licença está vazio. Por isso entra o `app/assets/fonts/OFL.txt`. Ele está pronto no branch `claude/busy-carson-6gzm77` (passo 5 da seção 1). É uma cópia exata do `OFL.txt` do repositório oficial da fonte (`andrew-paglinawan/QuicksandFamily`), idêntico ao do Google Fonts. A linha de copyright dele é a mesma gravada nos `.ttf`.
- **Animações Lottie** (`assets/animations/loader.json` e `progress-bar.json`): vieram do site da LottieFiles. **Nunca foram usadas.** Nenhum código as referencia, o `pubspec.yaml` não declara `assets/animations/` (então não vão no APK), e o app não depende do pacote `lottie`. Elas entraram no segundo commit do app e ficaram sem uso desde então. Por isso saem do histórico na própria reescrita (passo 1c), sem precisar baixar nada novo. Se um dia o app precisar de uma animação, baixe-a da LottieFiles e registre a licença junto, como no `OFL.txt`.

**Licença do projeto: Apache-2.0** (decidida em 16/12/2026).

- **Onde fica:** um `LICENSE` na raiz, que vale para `api/` e `app/`. Ele está pronto no branch `claude/busy-carson-6gzm77` (passo 5 da seção 1). É uma cópia exata de `https://www.apache.org/licenses/LICENSE-2.0.txt` (SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`).
- **Por quê:**
  - Ela não autoriza o uso de marcas (seção 6 da própria licença, "Trademarks"): uma cópia não pode usar o nome "SACA" nem o logo.
  - Não entra em conflito com os termos da App Store, inclusive com contribuições de outras pessoas.
  - Combina com as licenças MIT, BSD e Apache, comuns entre as dependências do Flutter e do NuGet.
- **O que fica liberado:** qualquer pessoa pode fazer uma versão fechada, inclusive paga, desde que não use o nome nem o logo.
- **Na migração (opcional):** conferir a licença de cada dependência (`pubspec.lock` e `Directory.Packages.props`) antes de abrir o PR.
- **Versões anteriores:** o histórico de antes da migração fica público sem licença. A Apache-2.0 vale a partir do commit que adiciona o `LICENSE`.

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
- Tamanho do PR da migração (cerca de 300 arquivos e 70 commits), abaixo dos limites do filtro de pastas.
- Remoção dos endereços:
  - O comando do passo 1b encontrou exatamente os 3 endereços, e nenhum deles está nos arquivos atuais do app.
  - Depois do passo 1c, nenhum endereço restou no histórico. As 12 ocorrências viraram `***REMOVED***`, e nenhum arquivo atual mudou.
  - O caminho relativo `../enderecos.txt` com `git -C` funciona.
- `OFL.txt`: as cópias do repositório da Quicksand e do Google Fonts são idênticas. O copyright confere com os metadados dos 4 arquivos `.ttf` do app (Quicksand 3.000), e o campo de licença desses arquivos está vazio.
- Animações Lottie: o passo 1c, com `--invert-paths --path app/assets/animations/`, tira as duas do histórico inteiro. Os 54 commits do `main` do app continuam lá, e os arquivos atuais passam de 117 para 115. Com `--path assets/animations/`, sem o `app/`, nada é removido.

**Verificado na execução de 17/12/2026 (branch `chore/monorepo`):**

- **API, a partir de `api/`, com o .NET SDK 10.0.116:**
  - `dotnet build SACA.sln -c Release`: 0 avisos e 0 erros.
  - Testes unitários: 59/59. Testes de integração com Testcontainers: 78/78.
  - Imagem Docker com `context: api` e `file: api/Dockerfile`, como no `api.yml`: compila e roda como usuário sem privilégios.
  - No ambiente da execução, a imagem só compilou com o certificado do proxy local injetado num Dockerfile temporário. O `api/Dockerfile` não mudou.
- **`app/` contra o head do saca-ft#5 (`ba349e6`):** os arquivos são idênticos, menos o que o plano prevê. Saíram `.github/` (foi para a raiz) e as animações. Entrou o `OFL.txt`. Mudaram o `README.md` e o `docs/PLANO_DE_MELHORIAS.md`.
- **`api/` contra o head do saca#16 (`d3853e3`):** todos os arquivos só mudaram de pasta, menos o `README.md`.
- **Histórico do branch:** nenhum dos 3 endereços e nenhuma animação aparece. O `git log --follow` mostra 21 commits em `app/lib/main.dart` e 39 em `api/src/Program.cs`.
- **Simulação do merge:** os resultados estão na seção "Ordem do merge".

**Não verificado:**

- O lado do app (`flutter analyze`, `flutter test` e os builds Android e iOS) não rodou: não havia Flutter no ambiente. O conteúdo de `app/` é o do saca-ft#5, que passou no CI dele, e o PR da migração vai rodar o `app.yml`.
- Os workflows não rodaram no GitHub. Isso também acontece no PR da migração.
