# Privacidade: o que responder na Play Console

Respostas para a versão 0.4.1 do app, conferidas no código do app e da API. Se o app passar a coletar outro dado (por exemplo, com o Sentry ligado), atualize esta página, a [política](../api/src/Pages/privacidade.html) e o formulário.

| Campo | Valor |
|---|---|
| Política de privacidade | `https://saca.taciosc.com/privacidade` |
| Link para excluir a conta | `https://saca.taciosc.com/privacidade#excluir-conta` |
| Variável `PRIVACY_POLICY_URL` do environment `lojas` | `https://saca.taciosc.com/privacidade` |

A política muda em **Play Console → Política e programas → Conteúdo do app**. Os nomes dos menus podem variar.

## Segurança dos dados

| Pergunta | Resposta |
|---|---|
| O app coleta ou compartilha dados dos tipos listados? | Sim |
| Todos os dados são criptografados em trânsito? | Sim (só HTTPS) |
| Como o usuário cria a conta? | Nome de usuário e senha |
| Link para excluir a conta | O da tabela acima |
| Dá para pedir a exclusão de parte dos dados sem excluir a conta? | Sim, removendo as imagens no app. Use o mesmo link |

### Tipos de dados

Para todos os itens abaixo: **coletado** (sim), **compartilhado** (não), **processado de forma temporária** (não) e **opcional** (a prancha funciona sem conta).

| Categoria | Tipo | Finalidade |
|---|---|---|
| Informações pessoais | Nome (o nome de usuário, que o app mostra em "Olá, …") | Funcionalidade do app, gerenciamento da conta |
| Informações pessoais | Endereço de e-mail | Funcionalidade do app, gerenciamento da conta |
| Informações pessoais | IDs do usuário | Funcionalidade do app, gerenciamento da conta |
| Fotos e vídeos | Fotos | Funcionalidade do app |
| Atividade no app | Outro conteúdo gerado pelo usuário (o nome de cada imagem) | Funcionalidade do app |

Hetzner, AWS e Resend tratam os dados em nome do SACA. A Google chama isso de "provedor de serviços", e [não conta como compartilhamento](https://support.google.com/googleplay/android-developer/answer/10787469).

### O que não marcar

- **Localização:** a API remove a localização das fotos e não deduz o local pelo IP.
- **Registros de falhas e diagnóstico:** o Sentry está no código, mas só liga com a variável `SENTRY_DSN`, que não está definida.
- **IDs do dispositivo, compras, contatos, mensagens, histórico e áudio:** o app não coleta.

## Público-alvo

- **Anúncios:** o app não tem.
- **Crianças:** a política diz que a conta é criada e administrada por um adulto responsável. Mantenha a faixa etária já declarada na Play Console, com o compromisso de seguir a política para famílias.
