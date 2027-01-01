# SACA: API

> Esta é a pasta `api/` do monorepo SACA (veja o [README da raiz](../README.md)). Os comandos abaixo rodam a partir de `api/`.

API REST de um álbum de imagens por categorias: cada usuário tem as próprias
imagens, e há também imagens compartilhadas, visíveis para todos (inclusive
visitantes sem login).

- **Stack:** ASP.NET Core (.NET 10 LTS), PostgreSQL 18 com EF Core 10, Amazon
  S3 para os arquivos, autenticação JWT com ASP.NET Core Identity.
- **Imagens:** validadas pelo conteúdo (JPEG, PNG, GIF, WebP, até 10 MB) e
  reprocessadas com SkiaSharp. O processamento aplica a orientação EXIF,
  remove os metadados (inclusive GPS) e pode redimensionar e comprimir.
- **Deploy:** imagem Docker publicada no GHCR pelo GitHub Actions e implantada
  no Dokploy.

## Rodando localmente

Precisa só de Docker. O compose sobe a API, o PostgreSQL e um S3 local
([s3mock](https://github.com/adobe/S3Mock)).

```bash
cp .env.example .env
```

Preencha o `.env`. A chave JWT precisa de pelo menos 32 caracteres, e a senha
do usuário inicial segue as [regras de senha](#autenticação-v0auth).

```bash
docker compose up --build
```

- API: http://localhost:8080 (`GET /` responde com a versão)
- Swagger (só em Development): http://localhost:8080/swagger
- Imagens: http://localhost:9090/saca-local/...

Na primeira subida a API aplica as migrations, cria as roles e o usuário
inicial e semeia as categorias e as imagens de exemplo. Se algum desses passos
falhar, a aplicação não sobe e o log diz o motivo.

A prancha compartilhada também é aplicada num banco que já existe, uma vez por
versão: inclui as palavras novas e não mexe nas imagens atuais nem nas pessoais.
Se o S3 falhar ou demorar mais de 20 segundos nessa hora, a API sobe com a
prancha anterior e tenta de novo na próxima subida. Veja
[docs/SIMBOLOS.md](../docs/SIMBOLOS.md).

Para rodar fora do Docker, use `dotnet run --project src`, com um PostgreSQL
acessível e as mesmas variáveis do `.env` exportadas.

## Testes

```bash
dotnet test SACA.sln
```

- `tests/SACA.Tests.Unit`: processamento de imagens, validação, montagem de
  URLs e o serviço do S3 (com dublês).
- `tests/SACA.Tests.Integration`: a API inteira contra um PostgreSQL e um S3
  reais, em containers ([Testcontainers](https://dotnet.testcontainers.org/)).
  Precisa de Docker.

A CI roda os dois projetos a cada push e pull request.

### Contrato da API

O arquivo `openapi.json` guarda o contrato (rotas, campos e tipos), e um teste
falha quando a API muda e ele não. Versões antigas do app continuam instaladas,
então campos e rotas novos são aditivos, e nada que uma versão publicada use pode
sair. Para gravar uma mudança de propósito:

```bash
UPDATE_OPENAPI=1 dotnet test tests/SACA.Tests.Integration --filter OpenApiContractTests
```

Depois confira o diff do arquivo antes do commit.

## Configuração

Tudo pode vir de variáveis de ambiente. O `__` separa os níveis, por exemplo
`AppOptions__Token__SecurityKey`.

| Variável | Para quê |
| --- | --- |
| `ConnectionStrings__DefaultConnection` | Conexão com o PostgreSQL. |
| `AppOptions__Token__SecurityKey` | Chave de assinatura dos JWT. Mínimo de 32 caracteres, senão a API não sobe. |
| `AppOptions__Token__Expiration` | Validade do token de acesso, em horas (padrão do appsettings: 7). |
| `AppOptions__Token__RefreshExpirationDays` | Sessão com "lembrar de mim", em dias (padrão 30). |
| `AppOptions__Token__SessionRefreshExpirationHours` | Sessão sem "lembrar de mim", em horas (padrão 12). |
| `AppOptions__Users__0__Email`, `__UserName`, `__Password`, `__Roles__0` | Usuário inicial, criado só se ainda não existir. O `UserName` é o nome mostrado no app. |
| `AWSOptions__AwsAccessKeyId`, `AWSOptions__AwsSecretAccessKey` | Credenciais do S3. |
| `AWSOptions__S3__BucketName`, `AWSOptions__S3__BucketRegion` | Bucket e região. |
| `AWSOptions__S3__ServiceUrl` | Endpoint de um S3 compatível (MinIO, s3mock). Vazio: AWS. |
| `AWSOptions__S3__PublicUrl` | Endereço público das imagens, por exemplo uma CDN na frente do bucket. |
| `AWSOptions__S3__PresignedUrlMinutes` | Maior que 0: entrega URLs pré-assinadas com essa validade (máximo 10080), e o bucket pode ser privado. |
| `EmailOptions__ResendApiKey`, `EmailOptions__From` | E-mail de recuperação de senha, pelo [Resend](https://resend.com). O remetente (ex.: `SACA <nao-responda@exemplo.com>`) precisa ser de um domínio verificado lá. Sem os dois, `POST /v0/auth/password/forgot` responde 503. |
| `AllowedOrigins__0`, `AllowedOrigins__1`... | Origens liberadas no CORS (o front-end). |
| `RateLimiting__Auth__PermitLimit` / `__WindowSeconds` | Limite de login e cadastro por IP (padrão: 10 por minuto). |
| `RateLimiting__Refresh__PermitLimit` / `__WindowSeconds` | Limite de refresh e logout por IP (padrão: 30 por minuto). |
| `RateLimiting__PasswordReset__PermitLimit` / `__WindowSeconds` | Limite de pedidos de código para recuperar a senha, por IP (padrão: 5 a cada 15 minutos). |
| `Database__SeedOnStartup` | `false` desliga migrations e seed na subida (padrão `true`). |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | Liga o OpenTelemetry (traces, métricas e logs via OTLP). Sem ela, nada é instalado. |
| `OTEL_SERVICE_NAME`, `OTEL_EXPORTER_OTLP_PROTOCOL`, `OTEL_EXPORTER_OTLP_HEADERS` | Ajustes padrão do OpenTelemetry (nome do serviço, protocolo, autenticação no coletor). |

Fora de `ASPNETCORE_ENVIRONMENT=Production`, os arquivos ficam sob o prefixo
`dev/` do bucket.

## API

Todas as rotas exigem `Authorization: Bearer <token>`, exceto as marcadas como
anônimas.

### Autenticação (`/v0/auth`)

| Rota | Descrição |
| --- | --- |
| `POST /signin` (anônima) | `{ email, password, remember }`. Devolve o usuário, `token` (acesso) e `refreshToken`, com as datas de expiração. A conta é procurada só pelo e-mail. |
| `POST /signup` (anônima) | `{ userName, email, password, confirmPassword }`. Cria o usuário (role `User`) e já devolve a sessão, com o "lembrar de mim" ligado. O `userName` é o nome da pessoa: pode se repetir e aceita letras (com acento), números, espaços e os sinais `- . _ @ + '`. O e-mail é único. |
| `POST /refresh` (anônima) | `{ refreshToken }`. Troca por um novo par de tokens. Cada refresh token vale uma vez. Reapresentar um já usado (passada a tolerância de 30 s) revoga a sessão inteira. A troca é atômica: se a emissão do par novo falhar, o token antigo continua valendo. |
| `POST /signout` (anônima) | `{ refreshToken }`. Encerra a sessão (204). |
| `PUT /password` | `{ currentPassword, newPassword, refreshToken? }`. Troca a senha, encerra as sessões em todos os aparelhos e devolve uma sessão nova. Com o `refreshToken` da sessão atual, a nova mantém o "lembrar de mim". |
| `POST /password/forgot` (anônima) | `{ email }`. Envia um código por e-mail. Responde 202 exista a conta ou não, e 503 se o envio de e-mails não estiver configurado. |
| `POST /password/reset` (anônima) | `{ email, code, newPassword, remember }`. Cria uma senha nova com o código, encerra as outras sessões e já devolve a sessão. O código vale 30 minutos, uma vez, e deixa de valer depois de 5 erros. |
| `DELETE /user` | Remove a própria conta, com as imagens. |
| `DELETE /user/{id}` | Remove outro usuário (Superuser). |

Uma senha nova precisa ter de 8 a 128 caracteres e não pode ser fácil de
adivinhar: só números, palavras e nomes comuns (com ou sem números), sequências
e repetições. Não há exigência de número, maiúscula ou símbolo. As regras valem
ao criar a conta, trocar ou recuperar a senha. As listas ficam em
`src/Data/EasyPasswords`: para recusar outra palavra, basta incluí-la em
minúsculas e sem acento.

O token de acesso deixa de valer na hora quando o usuário é removido ou troca a
senha.

### Categorias, imagens e usuários

| Rota | Descrição |
| --- | --- |
| `GET /v0/categories` (anônima) | Visitante: categorias comuns com as imagens compartilhadas. Logado: as categorias do usuário com as imagens dele e as compartilhadas. Com um token que não vale (vencido, revogado), responde 401 em vez de tratar como visitante, para o cliente renovar a sessão. |
| `GET /v0/categories/{id}` | Uma categoria do usuário. |
| `GET /v0/images` | Imagens do usuário. Aceita paginação. |
| `GET /v0/images/{id}` | Uma imagem do usuário. |
| `POST /v0/images` | Envia uma imagem (`multipart/form-data`): `file`, `categoryId` e, opcionais, `name` (sem ele, vale o nome do arquivo), `resizeWidth`, `resizeHeight` e `compress`. |
| `PUT /v0/images/{id}` | Atualiza uma imagem do usuário. Mesmo formulário, com tudo opcional: sem `file`, só o nome e a categoria mudam, sem reenviar o arquivo; sem `categoryId`, a imagem continua na categoria atual. |
| `DELETE /v0/images/{id}` | Remove uma imagem do usuário. |
| `POST /v0/images/superuser` | Envia uma imagem compartilhada (Superuser). |
| `DELETE /v0/images/superuser/{id}` | Remove qualquer imagem (Superuser). |
| `GET /v0/users` | Lista os usuários com as roles (Superuser). Aceita paginação. |
| `GET /v0/users/{id}` | Um usuário (o próprio, ou qualquer um para o Superuser). |

**Paginação:** `?page=1&pageSize=20` (`pageSize` até 100). Sem esses
parâmetros a lista vem inteira. O total sai sempre no cabeçalho
`X-Total-Count`.

**Erros:** respostas no formato
[ProblemDetails](https://www.rfc-editor.org/rfc/rfc9457): 400 (validação ou
regra de negócio), 401, 403, 404, 429 (limite de requisições), 502 (falha no
S3) e 503 (envio de e-mails não configurado).

### Saúde

| Rota | Descrição |
| --- | --- |
| `GET /health` | Banco, acesso ao S3 e versão da imagem. O deploy confere o commit aqui. Sem acesso ao S3 o status é `Degraded`, com resposta 200: a prancha funciona, mas o envio de fotos falha. O resultado do S3 vale por 5 minutos. |
| `GET /health/live` | Só o processo. Usada pelo `HEALTHCHECK` do container. |
| `GET /health/ready` | Pronta para atender (banco acessível). |

O workflow `.github/workflows/saude.yml` consulta o `/health` a cada 6 horas. Se
o status não for `Healthy`, ele falha e o GitHub avisa por e-mail.

### Política de privacidade

`GET /privacidade` (anônima) serve a página `src/Pages/privacidade.html`. É o
endereço cadastrado nas lojas e mostrado nos Ajustes do app, então a rota não
pode mudar. A seção `/privacidade#excluir-conta` é o link de exclusão de conta
que a Google Play exige. Ao mudar o texto, atualize a data no topo.

## Deploy

A cada push na `main`, o workflow `.github/workflows/api.yml` (só quando há mudanças em `api/`):

1. roda os testes;
2. publica a imagem no GHCR, com o commit em `APP_VERSION`;
3. dispara o deploy no Dokploy e espera o `/health` responder com o novo
   commit.

As migrations são aplicadas pela própria API ao subir. As variáveis de
produção ficam no Dokploy, não no repositório.
