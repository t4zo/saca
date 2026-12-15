# Changelog

Todas as mudanças relevantes do SACA ficam registradas aqui.
O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e as versões seguem o [SemVer](https://semver.org/lang/pt-BR/).

## [Não publicado] — próxima versão: 0.4.0+42

### Segurança
- A sessão fica no armazenamento seguro do sistema (Keystore/Keychain), e não mais no `SharedPreferences`.
- HTTP sem criptografia só é aceito em builds de desenvolvimento. Os builds de release exigem HTTPS.
- A URL da API é definida em tempo de compilação (`--dart-define-from-file`), e os arquivos `.env` não vão mais dentro do app.
- O token não aparece mais nos logs, e os logs de requisição só existem em debug.

### Corrigido
- Sessão expirada ou inválida: o app sai da conta sozinho, inclusive quando a API responde 401.
- A primeira fala já sai em português do Brasil.
- Travamentos ao cadastrar, ao remover a conta e com respostas inesperadas da API.
- A tela de conta não estoura mais em telas pequenas ou na horizontal.

### Alterado
- Flutter 3.50, Android com targetSdk 36 e iOS 15 com o ciclo de vida UIScene.
- Navegação com as abas "Prancha" e "Conta", tema Material 3 e modo escuro.
- Mensagens de erro claras (sem conexão, sessão expirada, servidor fora do ar), com "Tentar novamente".
- Nova arquitetura: um único cliente HTTP, repositórios e estado com Riverpod 3.

### Adicionado
- Testes automatizados, incluindo o fluxo principal do app, e CI no GitHub Actions (análise, formatação, testes e builds Android e iOS).
- Dependabot para manter as dependências em dia.
- Envio opcional de travamentos ao Sentry, sem dados pessoais (ligado só quando `SENTRY_DSN` é definido).

## [0.3.0] — publicada nas lojas

Última versão antes deste registro. O histórico anterior está no `git log`.
