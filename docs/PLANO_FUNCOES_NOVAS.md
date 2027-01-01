# Plano: categoria da imagem e voz própria

> **Situação em 01/01/2027:** nada foi implementado. A categoria da imagem está definida. Na voz, falta decidir onde guardar as gravações (seção 5). Favoritos e ordem ficaram para depois (anexo).

## Resumo

| Entrega | Versão do app | O que a pessoa ganha | Muda a API? |
|---|---|---|---|
| 1. Categoria da imagem | 0.5.0 | Escolher onde a foto entra (Pessoas, Verbo, Social…) e mudar depois | Sim, um acréscimo pequeno |
| 2. Voz própria | 0.6.0 | Gravar a voz da família para cada imagem, no lugar da voz do aparelho | Depende de onde guardar; no mínimo, o texto da política |

Cada entrega é um PR separado. A voz fica numa versão própria porque pede a permissão do microfone e mexe na fala, que é a função principal do app.

## 1. Decisões

| Tema | Decisão |
|---|---|
| Categorias | Só as seis que existem. Criar categorias próprias fica fora por enquanto |
| Favoritos e ordem | Não agora. O desenho está no anexo, para quando for a hora |
| Onde guardar as gravações | **Em aberto.** A recomendação é começar no aparelho (seção 5) |
| Gravar voz sem conta | **Em aberto.** A recomendação é permitir, se as gravações ficarem no aparelho |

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

- **Foto nova:** a categoria já vem preenchida com a do filtro aberto na prancha. Com "Todas", vem "Pessoal".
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

### Câmera opcional, na mesma versão

O app pede a permissão da câmera sem dizer que ela é opcional. Nesse caso, a Google Play [supõe que a câmera com foco automático é obrigatória](https://developer.android.com/guide/topics/manifest/uses-feature-element) e pode esconder o app de tablets sem ela. A foto também pode vir da galeria, então a câmera não precisa ser obrigatória.

- Declarar `android.hardware.camera` e `android.hardware.camera.autofocus` com `required="false"` no `AndroidManifest.xml`.
- Conferir o pacote antes e depois com `aapt2 dump badging`, e cobrir com um teste em `android_manifest_test.dart`.
- Não muda nada para quem já tem o app.

## 4. Entrega 2: voz própria

### Como fica

No menu da imagem (modo edição), a opção "Gravar voz" abre:

```
  Água
  (o)  Gravar        até 10 segundos
  [Ouvir]  [Gravar de novo]
  [Apagar a voz gravada]      [Salvar]
```

- Imagem com gravação toca a gravação. As outras usam a voz do aparelho, como hoje.
- Vale para fotos e para as imagens compartilhadas. No modo edição, tocar numa imagem compartilhada passa a abrir o menu, e ela deixa de ficar apagada.
- Sem conta, o lápis do modo edição também aparece, e "Adicionar imagem" avisa que é preciso entrar. O PIN do cuidador continua valendo.
- Ajustes ganham "Usar vozes gravadas", ligado. Desligar não apaga nada.
- Se a gravação falhar ao tocar, o app fala o nome com a voz do aparelho. **Tocar numa imagem nunca pode ficar em silêncio.**

### Faixa de frase

- Nenhuma imagem da frase tem gravação: fala tudo de uma vez, como hoje.
- Alguma tem: toca em sequência, juntando as vizinhas sem gravação numa fala só. "Eu quero" (aparelho) + "água" (gravada).
- Tocar em outra imagem interrompe a frase.

### Parte técnica

Com as gravações no aparelho, que é a recomendação:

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
- **Entrar pela primeira vez no aparelho:** a conta começa com as gravações feitas antes, sem conta, para elas não sumirem.
- **Sair da conta:** as gravações **ficam** no aparelho, sem aparecer para outra conta. O app também sai sozinho quando a sessão vence, e apagar nessa hora perderia um trabalho que não tem cópia. Remover a conta apaga.
- **Cópia de segurança do Android:** por padrão, os arquivos do app entram no [backup da conta Google](https://developer.android.com/identity/data/autobackup), até 25 MB. Isso ajuda na troca de aparelho, mas precisa estar na política. Testar a restauração antes de prometê-la.

### Privacidade e loja: o que fazer na hora de publicar

Com as gravações no aparelho. Os passos seguem esta ordem:

1. **Política, antes do app.** Num PR da API, mudar `api/src/Pages/privacidade.html`: a data no topo; o microfone ao lado de "Câmera e fotos"; as gravações em "O que fica só no aparelho", com o backup do Android e como apagar. Atualizar também `docs/PRIVACIDADE_LOJAS.md`.
2. **Merge do PR.** O deploy da API publica a página sozinho.
3. **Conferir** em `https://saca.taciosc.com/privacidade` se a data e o texto novos aparecem. O endereço não muda, então não é preciso trocar o link na Play Console nem no app.
4. **Play Console → Política e programas → Conteúdo do app → Segurança dos dados.** Áudio que não sai do aparelho [não precisa ser declarado como coletado](https://support.google.com/googleplay/android-developer/answer/10787469). Conferir se a regra continua assim e manter o áudio desmarcado.
5. **Tag da 0.6.0**, teste interno e teste no aparelho.
6. **Promover para produção.** Se a Play Console pedir uma declaração sobre o microfone, responder que ele só é usado quando o cuidador toca em "Gravar".

**Testes:** toca a gravação quando existe; arquivo ausente ou corrompido cai na voz do aparelho; frase mista na ordem certa; novo toque cancela a frase; cancelar não substitui a gravação anterior; conta A não ouve a da B; sair mantém e remover a conta apaga; permissão negada. Som, microfone e Bluetooth só dá para conferir num aparelho.

## 5. Onde guardar as gravações: aparelho ou AWS

| | No aparelho | Na AWS (S3) |
|---|---|---|
| Aparelho novo ou segundo aparelho | Só pelo backup do Android, ainda a testar | Aparece ao entrar na conta |
| Sem conta | Funciona | Não funciona: precisa de conta |
| Sem internet | Funciona | Funciona depois de baixar. Gravar sem internet exige uma fila de envio |
| Privacidade | A voz não sai do aparelho, fora o backup do Android | A voz, talvez de uma criança, fica num servidor nos Estados Unidos |
| Política e loja | Explicar o microfone | Além disso, declarar o áudio como coletado e revisar o texto sobre crianças |
| API | Não muda | Tabela, rotas, validação de áudio e exclusão |
| Custo | Zero | Centavos por mês |

### O que a AWS exigiria

1. **Acesso privado.** As imagens de hoje abrem para quem tiver o endereço exato. Para voz, isso não serve. A saída é um **bucket separado e privado, só para as gravações**, com links assinados que vencem em poucos minutos. Assim não é preciso esperar o fechamento do bucket das imagens, que depende de as versões antigas do app saírem de uso.
2. **Gravação por pessoa e por imagem.** Cada conta pode gravar a própria voz para "Água", que é compartilhada. Então a gravação não cabe na tabela de imagens: precisa de uma tabela de usuário e imagem.
3. **Rotas novas** para enviar, baixar e apagar, conferindo tipo, tamanho e duração, com limite por conta. São aditivas: as versões instaladas não são afetadas.
4. **Cópia no aparelho mesmo assim.** A prancha precisa falar sem internet e sem atraso. Ou seja, a parte do aparelho é feita de qualquer jeito, e a AWS é um acréscimo.
5. **Sincronização.** Definir quem ganha quando dois aparelhos gravam a mesma palavra (proposta: a gravação mais recente) e enviar depois o que foi gravado sem internet.
6. **Exclusão.** Apagar a voz ao apagar a gravação, a imagem ou a conta, também no bucket novo.
7. **Consentimento.** A voz é um dado pessoal, e pode ser de uma criança. O envio seria uma escolha do responsável ("Guardar as vozes na minha conta"), desligada no começo.

**Custo:** o S3 cobra cerca de [US$ 0,023 por GB ao mês](https://aws.amazon.com/s3/pricing/). Mil contas com 30 gravações de 80 KB dão 2,4 GB, menos de US$ 0,10 por mês, fora a transferência. O custo não pesa na decisão; o que pesa é a privacidade e o trabalho.

### Recomendação

**Começar no aparelho e deixar a AWS como segunda etapa, opcional.** A primeira versão já entrega a voz sem internet e sem conta, e nada dela é jogado fora se a AWS vier depois. Vale ir direto para a AWS se usar a mesma conta em dois aparelhos, como o do cuidador e o da criança, for o caso comum.

## 6. Ordem de execução

- [ ] **PR 1 (API e app):** categoria da imagem e câmera opcional
- [ ] Versão 0.5.0 (build 46): teste interno, teste no aparelho, produção
- [ ] Decidir onde guardar as gravações
- [ ] **PR 2 (API):** política de privacidade com o microfone
- [ ] **PR 3 (app):** voz própria
- [ ] Versão 0.6.0 (build 47): passos de "Privacidade e loja"

Em cada PR: teste que falha primeiro, depois o código; `dart format`, `flutter analyze` e `flutter test`; testes da API quando ela mudar; CHANGELOG atualizado. A API vai ao ar no merge, e o app só depois.

### Teste no aparelho

**0.5.0:** adicionar uma foto em "Verbo" e movê-la para "Social"; fechar e abrir em modo avião; abrir a mesma conta num aparelho com a 0.4.3.

**0.6.0:** gravar, ouvir e regravar; frase mista; negar e liberar o microfone; receber uma ligação gravando; fone Bluetooth; modo avião; sair e entrar; repetir sem conta; usar com o TalkBack.

## 7. Fora deste plano

- Criar categorias próprias.
- Cortar silêncio ou ajustar o volume das gravações.
- Compartilhar uma prancha entre contas.
- iOS nas lojas. O código continua compatível, mas sem publicação.

## Anexo: favoritos e ordem (adiado)

Desenho guardado para quando for a hora. A recomendação era guardar no aparelho, liberar para quem não tem conta e fazer de "Favoritas" só um filtro, sem mudar as imagens de lugar. Símbolos em posição fixa são achados mais rápido ([Thistle e outros, 2018](https://pubs.asha.org/doi/10.1044/2018_AJSLP-17-0129)), num estudo com crianças sem deficiência.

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
