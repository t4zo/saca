# Plano: categoria, favoritos, ordem e voz própria

> **Situação em 01/01/2027:** proposta, nada foi implementado. As decisões da seção 1 precisam da sua confirmação antes de começar.

## Resumo

| Entrega | Versão do app | O que a pessoa ganha | Muda a API? |
|---|---|---|---|
| 1. Categoria da imagem | 0.5.0 | Escolher onde a foto entra (Pessoas, Verbo, Social…) e mudar depois | Sim, um acréscimo pequeno |
| 2. Favoritos e ordem | 0.5.0 | Filtro "Favoritas" e a prancha na ordem que o cuidador definir | Não |
| 3. Voz própria | 0.6.0 | Gravar a voz da família para cada imagem, no lugar da voz do aparelho | Só o texto da política de privacidade |

Cada entrega é um PR separado. A voz fica numa versão própria porque pede a permissão do microfone e mexe na fala, que é a função principal do app.

## 1. Decisões para confirmar

| # | Decisão | Recomendação | Por quê |
|---|---|---|---|
| A | Onde guardar favoritos, ordem e gravações | **No aparelho**, separados por conta | Funciona sem internet e sem conta, e a voz de ninguém sai do aparelho. O custo: a organização não aparece em outro aparelho com a mesma conta |
| B | O que "favorita" faz | **Um filtro "Favoritas"** ao lado de "Todas". A prancha não muda de lugar sozinha | Símbolos em posição fixa são achados mais rápido ([Thistle e outros, 2018](https://pubs.asha.org/doi/10.1044/2018_AJSLP-17-0129)). O estudo foi com crianças sem deficiência, então é um bom ponto de partida, não uma prova |
| C | Quem pode usar sem conta | **Favoritos, ordem e voz: todos.** Adicionar foto continua pedindo conta | Nada disso depende do servidor. Hoje, sem conta, não há modo edição |
| D | Categorias novas criadas pelo usuário | **Não agora**: escolher entre as 6 que existem | Criar, renomear e apagar categorias pede tela, regras na API e cuidado com as versões antigas. Vale esperar alguém pedir |

A decisão A é a que mais muda o trabalho. A seção 6 mostra como levar tudo para a conta depois, sem refazer o que foi feito.

## 2. Como funciona hoje

- Toda foto nova vai para "Pessoal" (categoria 1), fixo em `BoardNotifier.addImage`. O app só deixa editar imagens dessa categoria (`ImageItem.isEditable`).
- **A API já aceita qualquer categoria** ao criar uma imagem. Ao atualizar (`PUT /v0/images/{id}`), ela ignora a categoria.
- A ordem é a da API: por categoria e, dentro dela, pelo id.
- Tocar numa imagem chama `TtsService.speak(nome)`. A faixa de frase junta os nomes e fala tudo de uma vez.
- O modo edição só existe para quem entrou na conta, e pede o PIN do cuidador, se houver.

## 3. Entrega 1: categoria da imagem

### Como fica

```
  [ foto ]   Nome da imagem
             [ Bola              ]
             Categoria
             [ Substantivos    v ]
  [            Salvar            ]
```

- **Foto nova:** a categoria já vem preenchida com a do filtro aberto na prancha. Com "Todas" ou "Favoritas", vem "Pessoal".
- **Edição:** dá para trocar só a categoria, sem reenviar a foto.
- **Editável** passa a ser "imagem minha" (`userId` preenchido), em qualquer categoria.

### API

1. `ImageService.UpdateUserImageAsync`: se `CategoryId` vier maior que zero, conferir se existe e trocar. Zero ou ausente mantém a atual.
2. Aceitar uma atualização só com a categoria. Hoje, sem nome e sem arquivo, a resposta é 400.
3. Categoria inexistente: 400 "Categoria não encontrada", como na criação, e sem enviar nada ao S3.

Sem migration, sem campo novo na resposta e sem rota nova.

**Testes de integração** (`UpdateImageControllerTests`): troca só a categoria; troca com nome e arquivo; categoria inexistente não altera nada; **sem `categoryId`, mantém a categoria** (é o que as versões instaladas enviam); não move imagem de outra pessoa.

### App

| Arquivo | Mudança |
|---|---|
| `data/models/image_item.dart` | `isEditable` passa a ser `userId != null`. `personalCategoryId` fica só como padrão do formulário |
| `data/repositories/image_repository.dart` | `update` ganha `categoryId` opcional |
| `state/board_notifier.dart` | `addImage` e `updateImage` recebem a categoria |
| `ui/board/image_form_sheet.dart` | Campo "Categoria" e a checagem de "nada mudou" |

**Cuidado:** a prancha embutida não tem "Pessoal" (só as categorias 2 a 6). Se ela for a que está na tela, o formulário precisa incluir "Pessoal" mesmo assim.

**Testes:** categoria inicial conforme o filtro; trocar só a categoria envia só ela; foto em "Verbo" é editável; imagem compartilhada não é; formulário com a prancha embutida.

### Versões já instaladas

Uma foto colocada em "Verbo" aparece e fala normalmente na 0.4.3 e anteriores. Só não dá para editá-la ou removê-la por lá, porque essas versões só editam "Pessoal". Quem usa dois aparelhos resolve atualizando o outro.

## 4. Entrega 2: favoritos e ordem

### Como fica

- **Modo edição:** tocar em qualquer imagem abre o menu. Nas compartilhadas, ele tem "Favoritar". Nas suas, também "Editar" e "Remover". As compartilhadas deixam de ficar apagadas.
- **Prancha:** com pelo menos uma favorita, aparece o filtro "Favoritas", logo depois de "Todas".
- **Ordenar:** um botão no modo edição abre uma lista com miniatura, nome e alça para arrastar. Ela ordena o que o filtro mostra e tem "Restaurar a ordem original".

```
  Ordenar: Todas                 [Concluir]
  ----------------------------------------
  [img]  Quero                          =
  [img]  Água                           =
  [img]  Banheiro                       =
  ----------------------------------------
  Restaurar a ordem original
```

**Por que uma lista, e não arrastar na grade:** o Flutter já traz a lista reordenável, com rolagem automática e ações para leitor de tela. Arrastar na grade exigiria um pacote externo (o `reorderable_grid_view` não é atualizado desde 2023) ou código próprio. Se a lista se mostrar incômoda no uso, a grade pode vir depois, com os mesmos dados.

### Dados

Classe nova `BoardArrangement`, salva em JSON no `SharedPreferences`, com uma chave por conta e uma para quem não entrou:

```json
{ "favorites": [25, 21], "order": [9, 21, 22, 5] }
```

A leitura é síncrona, como a dos Ajustes, para a prancha abrir já na ordem certa, sem trocar de lugar na frente da pessoa.

**Regras:**
1. Sem `order`, vale a ordem de hoje.
2. Uma imagem que não está em `order` (foto nova, palavra nova da API) entra logo depois da que vem antes dela na ordem original. Nada que já foi ordenado sai do lugar por causa dela.
3. Ids que não existem mais são ignorados.
4. Ordenar com um filtro aberto só troca as imagens desse filtro entre si, nas posições que elas já ocupavam. O resto da prancha não se move.

**Entrar e sair da conta:**
- Sair mantém a organização da conta no aparelho (são só números de imagens, sem conteúdo). Ela volta quando a pessoa entrar de novo.
- Na primeira vez que uma conta entra no aparelho, ela começa com a organização de quem não tinha entrado.
- Remover a conta apaga a organização dela.

### App

| Arquivo | Mudança |
|---|---|
| `data/models/board_arrangement.dart` (novo) | Dados e as regras acima, sem depender de tela |
| `services/arrangement_storage.dart` (novo) | Leitura e gravação, no modelo do `SettingsStorage` |
| `state/arrangement_notifier.dart` (novo) | Favoritar, ordenar, restaurar; recarrega ao trocar de conta |
| `state/board_ui_state.dart` | O filtro deixa de ser só o id da categoria: todas, favoritas ou uma categoria |
| `ui/board/board_page.dart`, `image_actions.dart` | Filtro, estrela, menu para todas as imagens, modo edição sem conta |
| `ui/board/order_page.dart` (novo) | Tela "Ordenar" |
| `state/auth_notifier.dart` | Copiar na primeira entrada e apagar ao remover a conta |

**Modo edição sem conta:** o lápis aparece para todos. "Adicionar imagem" avisa que é preciso entrar e leva à aba Conta. O PIN do cuidador continua valendo.

**Testes:** as quatro regras, uma a uma; foto nova e palavra nova com ordem salva; favorita removida some do filtro; filtro "Favoritas" volta para "Todas" quando fica vazio; conta A não vê a organização da B; sair e entrar de novo mantém; dados ilegíveis voltam ao padrão; mover pelo leitor de tela.

### Aproveitar a 0.5.0

O app pede a permissão da câmera sem dizer que ela é opcional. Nesse caso, a Google Play [supõe que a câmera com foco automático é obrigatória](https://developer.android.com/guide/topics/manifest/uses-feature-element) e pode esconder o app de tablets sem ela. Declarar `android.hardware.camera` e `android.hardware.camera.autofocus` com `required="false"` resolve. Antes, conferir o pacote gerado com `aapt2 dump badging`.

## 5. Entrega 3: voz própria

### Como fica

No menu da imagem (modo edição), a opção "Gravar voz" abre:

```
  Água
  (o)  Gravar        até 10 segundos
  [Ouvir]  [Gravar de novo]
  [Apagar a voz gravada]      [Salvar]
```

- Imagem com gravação toca a gravação. As outras usam a voz do aparelho, como hoje.
- Vale para fotos e para as imagens compartilhadas.
- Ajustes ganham "Usar vozes gravadas", ligado. Desligar não apaga nada.
- Se a gravação falhar ao tocar, o app fala o nome com a voz do aparelho. **Tocar numa imagem nunca pode ficar em silêncio.**

### Faixa de frase

- Nenhuma imagem da frase tem gravação: fala tudo de uma vez, como hoje.
- Alguma tem: toca em sequência, juntando as vizinhas sem gravação numa fala só. "Eu quero" (aparelho) + "água" (gravada).
- Tocar em outra imagem interrompe a frase.

### Parte técnica

| Item | Escolha |
|---|---|
| Gravar | Pacote `record` 7.2.0. Android e iOS, compatível com o nosso Flutter 3.50 |
| Tocar | Pacote `audioplayers` 6.8.1 |
| Formato | AAC em `.m4a`, mono, 64 kbps. 10 segundos dão cerca de 80 KB, e 100 gravações no tamanho máximo, 8 MB |
| Onde | `voices/<conta ou anon>/<id da imagem>.m4a`, na pasta privada do app |
| Gravação segura | Grava num arquivo temporário e só troca o atual ao tocar em "Salvar" |

| Arquivo | Mudança |
|---|---|
| `services/voice_storage.dart` (novo) | Achar, salvar, apagar e copiar gravações |
| `services/voice_recorder.dart` (novo) | Permissão, gravar e parar; isola o pacote `record` |
| `services/speech_service.dart` (novo) | Decide entre gravação e voz do aparelho, fala a frase e cancela |
| `services/tts_service.dart` | Avisar quando a fala termina, para a sequência da frase |
| `ui/board/voice_sheet.dart` (novo) | Tela de gravação |
| `AndroidManifest.xml` | `RECORD_AUDIO` e microfone com `required="false"`, para não esconder o app de aparelhos sem ele |
| `Info.plist` | Texto do pedido de microfone |

### Casos que precisam de cuidado

- **Permissão negada:** explicar o motivo. Se o Android não perguntar mais, dizer como liberar nas configurações do aparelho. O pedido só aparece ao tocar em "Gravar".
- **Ligação ou app em segundo plano:** para a gravação e descarta o trecho.
- **Imagem renomeada:** a gravação pode dizer o nome antigo. O formulário avisa e oferece gravar de novo.
- **Imagem removida:** a gravação só é apagada depois que o "Desfazer" passa.
- **Sair da conta:** as gravações **ficam** no aparelho, sem aparecer para outra conta. O app também sai sozinho quando a sessão vence, e apagar nessa hora perderia um trabalho que não tem cópia. Remover a conta apaga.
- **Cópia de segurança do Android:** por padrão, os arquivos do app entram no [backup da conta Google](https://developer.android.com/identity/data/autobackup), até 25 MB. Isso ajuda na troca de aparelho, mas precisa estar na política. Testar a restauração antes de prometê-la.

### Privacidade e loja

1. **Política** (`api/src/Pages/privacidade.html`): incluir o microfone e as gravações em "O que fica só no aparelho", o backup do Android e como apagar. Publicar **antes** da 0.6.0.
2. **Segurança dos dados:** áudio que não sai do aparelho [não precisa ser declarado como coletado](https://support.google.com/googleplay/android-developer/answer/10787469). Conferir o formulário na hora do envio.
3. **`docs/PRIVACIDADE_LOJAS.md`:** atualizar a linha que diz que o app não coleta áudio.

**Testes:** toca a gravação quando existe; arquivo ausente ou corrompido cai na voz do aparelho; frase mista na ordem certa; novo toque cancela a frase; cancelar não substitui a gravação anterior; conta A não ouve a da B; sair mantém e remover a conta apaga; permissão negada. Som, microfone e Bluetooth só dá para conferir num aparelho.

## 6. Depois, se fizer falta: levar tudo para a conta

Só vale começar se alguém precisar da mesma organização em dois aparelhos.

- **Favoritos e ordem:** uma tabela por usuário e duas rotas novas (`GET` e `PUT /v0/board/arrangement`), com o mesmo JSON do aparelho. Em caso de conflito, vale a última gravação.
- **Gravações:** só depois de fechar o acesso público às imagens no S3. Hoje, um arquivo enviado abre para quem tiver o endereço exato, e voz de família não deve começar assim. Também muda a política e o formulário da loja, porque o áudio passa a ser coletado.

## 7. Ordem de execução

- [ ] Confirmar as decisões A a D
- [ ] **PR 1 (API e app):** categoria da imagem
- [ ] **PR 2 (app):** favoritos, ordem, modo edição sem conta e câmera opcional
- [ ] Versão 0.5.0 (build 46): teste interno, teste no aparelho, produção
- [ ] **PR 3 (API):** política de privacidade com o microfone
- [ ] **PR 4 (app):** voz própria
- [ ] Versão 0.6.0 (build 47): teste interno, teste no aparelho, formulário da loja, produção

Em cada PR: teste que falha primeiro, depois o código; `dart format`, `flutter analyze` e `flutter test`; testes da API quando ela mudar; CHANGELOG atualizado. A API vai ao ar no merge, e o app só depois.

### Teste no aparelho

**0.5.0:** adicionar uma foto em "Verbo", movê-la para "Social", favoritar e ordenar; fechar e abrir em modo avião; sair e entrar; repetir sem conta; usar com o TalkBack; abrir a mesma conta num aparelho com a 0.4.3.

**0.6.0:** gravar, ouvir e regravar; frase mista; negar e liberar o microfone; receber uma ligação gravando; fone Bluetooth; modo avião; sair e entrar.

## 8. Fora deste plano

- Criar categorias próprias.
- Cortar silêncio ou ajustar o volume das gravações.
- Compartilhar uma prancha entre contas.
- iOS nas lojas. O código continua compatível, mas sem publicação.
