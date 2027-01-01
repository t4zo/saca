# Changelog

Todas as mudanças relevantes do SACA ficam registradas aqui.
O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e as versões seguem o [SemVer](https://semver.org/lang/pt-BR/).

## [Não publicado]

## [0.5.0]

Build 46. Precisa da API que aceita a categoria ao atualizar uma imagem.

### Adicionado
- Categoria da imagem: ao adicionar ou editar uma foto, dá para escolher entre Pessoal, Pessoas, Verbo, Substantivos, Adjetivos e Social. A imagem nova já vem com a categoria do filtro aberto na prancha ou, com "Todas", em Pessoal.

### Alterado
- Suas imagens podem ser editadas e removidas em qualquer categoria. Até a 0.4.3, uma foto fora de "Pessoal" aparece e fala, mas não abre para edição.
- A câmera deixa de ser obrigatória para instalar o app. Tablets sem câmera, ou sem foco automático, podem encontrá-lo na Google Play e usar fotos da galeria.

### Corrigido
- Sem permissão para a câmera, ou num aparelho sem câmera, o formulário da imagem explica o motivo. Antes, nada acontecia.

## [0.4.3] — 2027-01-01

Build 45. Publicada em produção na Google Play em 2027-01-01, depois do teste interno (tag `app-v0.4.3`). Não foi enviada para a App Store.

### Adicionado
- Prancha básica dentro do app: a primeira abertura já mostra 25 palavras na hora, mesmo sem internet.
- Símbolos novos e nítidos, com 600x600 pixels. Eles vêm com o app e aparecem sempre, mesmo sem internet.
- Crédito dos símbolos da prancha nos Ajustes, em "Sobre".

### Corrigido
- Prancha offline completa: todas as imagens ficam no aparelho, e não só as que já tinham aparecido na tela.
- Android 11 ou mais novo: o app declara que usa o motor de voz do aparelho. Sem isso, alguns aparelhos podiam ficar sem fala.

### Na API (vale também para as versões já instaladas)
- Palavras novas na prancha: Sim, Não, Água, Banheiro, Dor, Mais e Parar. "Podes Ajudar" virou "Pode ajudar?".
- As 18 imagens que já existiam continuam iguais nas versões até a 0.4.2, para ninguém perder a prancha guardada no aparelho.
- Conta nova já começa com a sessão de 30 dias. Antes, durava 12 horas.

## [0.4.2] — 2026-12-25

Build 44. Enviada para o teste interno da Google Play em 2026-12-25 (tag `app-v0.4.2`). Não foi enviada para a App Store.

### Alterado
- As imagens guardadas no aparelho são reconhecidas mesmo quando o endereço delas vem com uma assinatura temporária. Prepara o app para as fotos deixarem de ter link público, sem perder a prancha offline.
- Senha nova: pelo menos 8 caracteres, sem exigir número nem letra minúscula. Senhas só com números ou fáceis de adivinhar são recusadas, com o motivo. As senhas atuais continuam valendo.

## [0.4.1] — 2026-12-25

Build 43. Enviada para o teste interno da Google Play em 2026-12-25 (tag `app-v0.4.1`). Não foi enviada para a App Store. Precisa da API com as rotas `/auth/password`.

### Adicionado
- **Trocar senha**, na aba Conta. Os outros aparelhos saem da conta.
- **Esqueci a senha**, na tela de entrar: um código chega por e-mail e serve para criar uma senha nova.

### Corrigido
- Fotos novas aparecem nítidas na prancha. Antes ficavam com no máximo 110x150 pixels; agora, até 600x600. As já enviadas só melhoram se a foto for trocada.
- Textos do sistema que apareciam em inglês, como "Voltar" e "Colar", ficam em português.

### Alterado
- Política de privacidade nova, com link nos Ajustes.
- iOS: o app se declara em português e informa que só usa criptografia isenta (HTTPS), o que evita a pergunta a cada envio.
- Dependências atualizadas (`cached_network_image` 4.1.2 e `path_provider` 2.1.7), sem mudança visível no app.

## [0.4.0] — 2026-12-24

Build 42. Enviada para o teste interno da Google Play em 2026-12-24 (tag `app-v0.4.0`). Não foi enviada para a App Store.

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
- Navegação com as abas "Prancha", "Ajustes" e "Conta", tema Material 3 e modo escuro.
- O botão "+" saiu da tela principal e foi para o modo edição.
- Sair da conta apaga do aparelho a cópia offline das imagens pessoais.
- Mensagens de erro claras (sem conexão, sessão expirada, servidor fora do ar), com "Tentar novamente".
- Nova arquitetura: um único cliente HTTP, repositórios e estado com Riverpod 3.

### Adicionado
- **Prancha offline:** abre na hora com a última versão salva no aparelho (dados e imagens) e atualiza da internet em segundo plano. Sem conexão, mostra um aviso.
- **Modo edição** com botão próprio ("Editar prancha"): adicionar, editar e remover ficam visíveis. Remover tem "Desfazer".
- **PIN do cuidador** (opcional): o modo edição, os Ajustes e a Conta só abrem com o PIN. Quem tem conta troca o PIN esquecido usando a senha.
- **Faixa de frase** (opcional): tocar em várias imagens monta uma frase ("eu quero água"), que pode ser falada inteira.
- **Filtro por categoria** acima da grade.
- **Aba Ajustes:** tamanho das imagens (pequeno, médio, grande), velocidade, tom e voz da fala, com "Testar voz".
- **Acessibilidade:** cada imagem é um botão com o nome para TalkBack e VoiceOver, o rótulo fica fora da imagem e usa o contraste do tema, há vibração ao tocar e a grade se ajusta à largura da tela (tablets e modo paisagem).
- Estados de tela: esqueleto enquanto carrega e mensagens específicas para a prancha vazia.
- Conta: validação do formato do e-mail e botão para mostrar ou ocultar a senha.
- Link para a política de privacidade nos Ajustes (quando `PRIVACY_POLICY_URL` é definido).
- Testes automatizados, incluindo o fluxo principal do app, e CI no GitHub Actions (análise, formatação, testes e builds Android e iOS).
- Dependabot para manter as dependências em dia.
- Envio opcional de travamentos ao Sentry, sem dados pessoais (ligado só quando `SENTRY_DSN` é definido).

## [0.3.0] — publicada nas lojas

Última versão antes deste registro. O histórico anterior está no `git log`.
