# Símbolos da prancha

As imagens da prancha compartilhada ficam em `api/src/Data/Seed/Images` (enviadas ao S3 pela API) e em `app/assets/board` (embutidas no app). As duas pastas têm os mesmos arquivos.

## Quem vê qual imagem

- **App a partir da 0.4.3:** mostra o símbolo embutido no lugar do mesmo símbolo da API, ou de um mais antigo. Ele aparece mesmo sem internet, sem precisar ser baixado. Fotos pessoais, imagens incluídas pelo Superuser e palavras mais novas que o app vêm da API.
- **App até a 0.4.2:** mostra a imagem da API e só guarda no aparelho as que já apareceram na tela. Por isso a API mantém o endereço das 18 imagens que já existiam: com um endereço novo, quem tinha a prancha inteira guardada ficaria sem ela até vê-la de novo com internet.

## Licença e créditos

As imagens são adaptações destes dois conjuntos e seguem a licença deles, a [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), e não a Apache-2.0 do resto do repositório:

- **[Mulberry Symbols](https://mulberrysymbols.org)**, copyright 2018-2026 Steve Lee.
- **[OpenMoji](https://openmoji.org)**, o projeto aberto de emojis e ícones.

A licença permite uso comercial. Ela pede o crédito (nos Ajustes do app, em "Sobre") e que uma adaptação destas imagens seja distribuída sob a mesma licença.

**O que foi mudado:** cada símbolo foi ampliado sobre um cartão branco com a cor da categoria na borda. Alguns foram combinados, tiveram a cor trocada ou ganharam elementos desenhados para o SACA, como mostra a tabela.

| Palavra | Mulberry | OpenMoji | Mudança |
|---|---|---|---|
| Eu | `happy_man`, `point_,_to` | | Combinados |
| Você | | `1FAF5` | Tom de pele |
| Nós | `happy_man`, `happy_lady` | | Combinados, com uma chave |
| Beber | `drink_3_,_to` | | |
| Comer | `eat_1_,_to` | | |
| Quero | `want_,_to` | | |
| Parar | | `270B` | Tom de pele, sobre um octógono |
| Bolo | `cake_slice` | | |
| Fruta | `fruit` | | |
| Leite | `milk_carton` | | |
| Sorvete | `ice_cream_2` | | |
| Suco de Laranja | `orange_juice` | | |
| Suco de Maçã | `apple_juice` | | |
| Água | `water` | | Água em azul |
| Banheiro | `toilet` | | |
| Dor | `stomach_ache` | | Com raios |
| Frio | | `1F9CA`, `2744` | Combinados |
| Gostoso | `yummy` | | |
| Quente | `fire` | | |
| Mais | `more` | | |
| Oi | `hello` | | |
| Obrigado | | `1F64F` | Tom de pele |
| Pode ajudar? | `help_,_to` | | |
| Sim | `correct` | | Verde e mais grosso |
| Não | `mistake_no_wrong` | | Vermelho |
| Gato (exemplo de imagem pessoal, só na API) | `cat` | | |

## Mudar uma imagem ou incluir uma palavra

1. Coloque o PNG (600x600) nas duas pastas.
2. Se a palavra for nova, inclua-a em `api/src/Data/Seed/Json/01Images.json` e em `app/assets/board/board.json`, com o mesmo id e a mesma categoria.
3. Suba juntos o número de `BoardFolder`, em `api/src/Data/Seed/Models/ImagesSeed.cs`, e o de `BundledBoard.version`, em `app/lib/services/bundled_board.dart`.
4. Atualize a tabela acima.

Uma palavra nova chega a todos os apps quando a API sobe. Isso também traz de volta as palavras da prancha inicial que o Superuser tiver removido. Já a imagem nova de uma palavra que existe só chega com a versão nova do app.
