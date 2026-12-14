# API da Rota da Luz

API em Go para o app do peregrino e o painel da associação, com PostgreSQL +
PostGIS. Por enquanto tem a rota de saúde, o pedido do código de entrada
por SMS ou e-mail, a confirmação dele, que abre a sessão do app, a
renovação e a saída da sessão, a conta com o perfil (`GET /v1/me`), o
cadastro do peregrino (`PUT /v1/me/profile`), o pacote offline da rota
(`GET /v1/route/package`) e o mapa offline (`GET /v1/route/map`)
([verificação](../docs/verificacao-por-codigo/README.md),
[sessão](../docs/sessao/README.md),
[cadastro](../docs/cadastro/README.md),
[pacote offline](../docs/pacote-offline/README.md),
[mapa offline](../docs/mapa-offline/README.md)). O painel usa uma sessão separada por cookie.

Usa só a biblioteca padrão para HTTP (`net/http`), `pgx` v5 para o banco,
[goose](https://github.com/pressly/goose) para as migrações,
[go-mail](https://github.com/wneessen/go-mail) para os e-mails e `log/slog`
com logs em JSON.

Nomes no código (pacotes, tipos, funções, variáveis, arquivos, rotas, campos
do JSON e variáveis de ambiente) ficam em inglês. Comentários, mensagens de
log e textos que o peregrino vê ficam em português.

## Rodar no computador

Precisa do Go 1.27 e do Docker.

```sh
cd api
docker compose up -d                 # PostgreSQL/PostGIS e Mailpit
cp .env.example .env                 # só na primeira vez
set -a; source .env; set +a          # carrega as variáveis no terminal
go run ./cmd/api                     # sobe a API na porta 8080
```

Em outro terminal:

```sh
curl localhost:8080/health           # {"status":"ok","database":"ok"}

# pede um código por SMS (ou "channel":"email" com um e-mail)
curl -X POST localhost:8080/v1/verifications -H 'Content-Type: application/json' \
  -d '{"channel":"sms","destination":"(12) 99123-4567","purpose":"app_login"}'

# confirma com o id da resposta e o código que chegou
curl -X POST localhost:8080/v1/verifications/<id>/confirmation \
  -H 'Content-Type: application/json' -d '{"code":"123456"}'
```

Nada sai para a internet: o e-mail cai no Mailpit (http://localhost:8025) e o
SMS é falso. Ele aparece no log da API e, com `SMS_PROVIDER=mailpit` (o
padrão), também no Mailpit, endereçado a `sms-5512991234567@sms.local`.

A API aplica as migrações do banco sozinha ao subir (veja
[migrations/README.md](migrations/README.md)).

Ctrl+C desliga a API com calma: ela para de aceitar conexões e espera as
requisições em andamento terminarem. `docker compose down` para os serviços
(os dados ficam nos volumes; `docker compose down -v` apaga tudo).

| Serviço | Endereço                           | Para quê                            |
| ------- | ---------------------------------- | ----------------------------------- |
| API     | http://localhost:8080              | a própria API                       |
| `db`    | localhost:5432                     | PostgreSQL 17 + PostGIS 3.5         |
| `mail`  | http://localhost:8025 (SMTP: 1025) | Mailpit, caixa falsa com os e-mails |

### Gravar a rota no banco

A rota (linha, etapas, pontos de carimbo e apoios) entra pelo comando
`import-route`, que lê um manifesto em JSON e o GPX ao lado dele
([especificação](../docs/rota/README.md)). Enquanto o traçado oficial não
chega, use a rota provisória ([decisão 0027](../docs/decisoes/0027-rota-provisoria.md)):

```sh
go run ./cmd/import-route -manifest data/rota-provisoria/rota.json
```

Ele aplica as migrações que faltam, grava tudo numa transação e diz no log o
que mudou. Rodar de novo com os mesmos arquivos não muda nada. Com um GPX
novo, troca a linha e as etapas, recalcula o `route_m` dos pontos e apoios e
soma 1 na versão; se algum ficar a mais de 500 m da linha nova, nada é
gravado e o log diz quais. Depois da primeira carga, os pontos de carimbo
só mudam pelo painel; `-replace-stamp-points` troca pelos do manifesto
enquanto nenhum carimbo tiver sido dado. Detalhes da rota provisória em
[data/rota-provisoria](data/rota-provisoria/README.md).

### Gerar o mapa offline

O mapa do corredor (PMTiles, ~10 MB) não fica no git. Gere uma vez com o
script, que precisa do Python e do tippecanoe
([detalhes](data/mapa/README.md)):

```sh
python3 -m venv /tmp/venv && /tmp/venv/bin/pip install pyarrow fsspec aiohttp shapely numpy pyproj
brew install tippecanoe
/tmp/venv/bin/python data/mapa/gerar_tiles.py data/rota-provisoria/rota.json data/mapa/rota-da-luz.pmtiles
```

e ponha o caminho em `ROUTE_TILES_FILE=data/mapa/rota-da-luz.pmtiles` no
`.env`. Sem ela, a API sobe sem mapa.

## Variáveis de ambiente

| Variável           | Padrão                                       | O que é                                                    |
| ------------------ | -------------------------------------------- | ---------------------------------------------------------- |
| `APP_ENV`          | (obrigatória)                                | `development` ou `production`                              |
| `PORT`             | `8080`                                       | porta HTTP da API                                          |
| `DATABASE_URL`     | (obrigatória)                                | conexão com o PostgreSQL, `postgres://...`                 |
| `SMS_PROVIDER`     | `mailpit` só em desenvolvimento               | `mailpit` ou `console` no computador; `zenvia` em produção  |
| `ZENVIA_API_TOKEN` | sem padrão                                   | token da API da Zenvia, só em produção (segredo)          |
| `ZENVIA_FROM`      | sem padrão                                   | identificador da conta de SMS na Zenvia, só em produção  |
| `SMTP_HOST`        | `localhost`                                  | servidor SMTP dos e-mails                                  |
| `SMTP_PORT`        | `1025`                                       | porta do SMTP                                              |
| `SMTP_USERNAME`    | vazio                                        | login do SMTP (vazio: sem login, como no Mailpit)          |
| `SMTP_PASSWORD`    | vazio                                        | senha do SMTP (segredo)                                    |
| `EMAIL_FROM`       | `Rota da Luz <nao-responda@rotadaluz.local>` | remetente dos e-mails                                      |
| `CODE_SECRET`      | sorteada ao subir                            | chave do HMAC dos códigos (segredo)                        |
| `CPF_KEY`          | fixa, só para desenvolvimento                | chave dos CPFs: 32 bytes em base64 (segredo)               |
| `PANEL_ORIGIN`     | `http://localhost:5173` só em desenvolvimento | origem HTTPS do painel em produção, sem caminho nem barra final |
| `TRUSTED_PROXIES`  | vazio                                        | IPs e redes dos proxies da frente, separados por vírgula   |
| `ROUTE_TILES_FILE` | vazio                                        | caminho do mapa offline (PMTiles); vazio: sem mapa         |

Em `production` a API não sobe com o SMS falso, sem uma `CODE_SECRET` de
pelo menos 32 bytes nem sem a `CPF_KEY`, e exige TLS no SMTP e no banco: a
`DATABASE_URL` precisa de `sslmode=verify-full`, a não ser que o banco esteja
na mesma máquina (`localhost` ou socket Unix, como o proxy do provedor). A `CPF_KEY`
não pode se perder: sem ela, os CPFs guardados não abrem mais. Sem
`ROUTE_TILES_FILE`, a API sobe e avisa no log em `production`; com um arquivo
que não é o mapa, não sobe.

### SMS de verificação

Em desenvolvimento, `mailpit` e `console` simulam os códigos e a API recusa
`zenvia`. Em produção, é obrigatório definir `SMS_PROVIDER=zenvia`,
`ZENVIA_API_TOKEN` e `ZENVIA_FROM`. Guarde o token fora do repositório.
A API confere o formato ao iniciar, sem fazer uma chamada paga. Só solicita
um SMS para um código de entrada no app ou no painel, nunca para o SOS.
O [aceite pela Zenvia](../docs/verificacao-por-codigo/README.md#42-sms-simulação-local-e-zenvia-em-produção)
não comprova a entrega. Antes do [piloto](../docs/piloto.md), valide custos,
orçamento e recebimento em um telefone autorizado.

Para testar sem enviar SMS, defina `TEST_DATABASE_URL` para um banco de
teste com PostGIS e rode `go test ./cmd/api -run '^TestZenviaLocal$' -count=1`.
Apenas o transporte da Zenvia é simulado no fluxo de verificação.

## Testes e checagens

Para conferir a subida da API, as migrações e a recuperação do banco com TLS
sem usar um ambiente de produção, veja o [ensaio local de hospedagem](../docs/piloto.md#conferir-a-recuperação-da-api-80).

```sh
go test ./...                        # testes (não precisam do banco)
TEST_DATABASE_URL=$DATABASE_URL go test ./internal/postgres/   # testes do repositório no banco
TEST_DATABASE_URL=$DATABASE_URL go test -coverprofile=cobertura.out ./...   # cobertura, como no CI
go tool cover -func=cobertura.out    # por função e o total (mínimo de 80%, decisão 0025)
go vet ./...                         # análise estática
gofmt -l .                           # lista arquivos fora do formato
```

## Rotas

| Método e endereço                          | O que faz                                                             |
| ------------------------------------------ | --------------------------------------------------------------------- |
| `GET /health`                              | 200 `{"status":"ok","database":"ok"}`, ou 503 se o banco não responde |
| `POST /v1/verifications`                   | pede (ou reenvia) um código por SMS ou e-mail                         |
| `POST /v1/verifications/{id}/confirmation` | confere o código do app e abre a sessão                               |
| `POST /v1/sessions/refresh`                | troca o token de renovação por um par novo                            |
| `DELETE /v1/sessions/current`              | encerra a sessão dona do token de acesso (rota protegida)             |
| `GET /v1/me`                               | devolve a conta dona do token, com o perfil (rota protegida)          |
| `PUT /v1/me/profile`                       | salva o perfil e completa a conta (rota protegida)                    |
| `GET /v1/route/package`                    | pacote offline da rota, com `ETag` e `304` (público)                  |
| `GET /v1/route/map`                        | mapa offline (PMTiles), com `ETag`, `Range` e `304` (público)         |

### Prazos e sobrecarga

Cada instância atende até **512 pedidos simultâneos** nas rotas rápidas (`/v1/me`,
sessões, perfil e confirmação) e até **64 pedidos simultâneos** à parte em
`POST /v1/verifications` (para lentidão no provedor de SMS/SMTP não travar o
restante da API) e até **64 downloads simultâneos** do mapa offline. Com tudo ocupado, a API responde na hora, sem fila:

```json
{ "error": "overloaded", "message": "Muita gente usando agora. Tentamos de novo daqui a pouco." }
```

com status `503` e `Retry-After: 5` (registrado no log em nível `WARN` com o
padrão real da rota). O `/health` fica fora desse limite. O pedido inteiro tem
15 s para chegar, a resposta 20 s para sair, a conexão parada fecha em 60 s e
os cabeçalhos têm até 16 KiB. Sem `pool_max_conns` na `DATABASE_URL`, o pool
usa 32 conexões por instância.

### `POST /v1/verifications`

```json
{ "channel": "sms", "destination": "(12) 99123-4567", "purpose": "app_login" }
```

`channel` é `sms` ou `email`; `purpose` só aceita `app_login` (app do
peregrino). O código do painel (`panel_login`) só nasce pelas rotas do painel,
depois da senha certa (decisão 0014); aqui ele dá `400 invalid_request`.
Resposta `201`:

```json
{
  "id": "0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c",
  "channel": "sms",
  "masked_destination": "(12) 9****-4567",
  "expires_at": "2027-03-10T09:10:00Z",
  "resend_at": "2027-03-10T09:01:00Z"
}
```

Erros vêm como `{"error": "...", "message": "..."}`, com `message` pronta
para a tela:

| HTTP | `error`                  | Quando                                                    |
| ---- | ------------------------ | --------------------------------------------------------- |
| 400  | `invalid_request`        | JSON quebrado, canal ou finalidade desconhecidos          |
| 415  | `unsupported_media_type` | o corpo não veio como `application/json`                  |
| 422  | `invalid_phone`          | celular inválido                                          |
| 422  | `invalid_area_code`      | DDD que não existe                                        |
| 422  | `invalid_email`          | e-mail inválido                                           |
| 429  | `resend_too_soon`        | menos de 60 s desde o último código (vem com `resend_at`) |
| 429  | `too_many_codes`         | passou do limite por hora ou por dia (vem com `retry_at`) |
| 503  | `send_failed`            | o SMTP ou o provedor de SMS não aceitou                   |

Os 429 trazem também o cabeçalho `Retry-After`, em segundos. Os limites por
destino contam só os pedidos da mesma finalidade, e 10 códigos errados em 24
horas no destino também dão `too_many_codes`. Por IP, por hora: 100 por IPv4
(pode ser CGNAT), 20 por rede /64 do IPv6 e 100 por rede /48
([decisão 0023](../docs/decisoes/0023-limites-dos-codigos.md)).

Atrás de um balanceador, ponha o endereço dele em `TRUSTED_PROXIES`: só das
conexões que vêm de lá a API lê o `X-Forwarded-For`, da direita para a
esquerda, até o primeiro endereço que não é de proxy. Sem a variável, vale o
endereço da conexão, e todo mundo atrás do balanceador dividiria o limite.
A API recusa `0.0.0.0/0` e `::/0`.

O `503 send_failed` também responde ao pedido por SMS quando o orçamento de
SMS da API inteira acabou: 200 por hora e 1.000 por dia
([decisão 0022](../docs/decisoes/0022-orcamento-de-sms.md)). O uso acima de
80% de uma janela vai para o log como aviso, e o último lugar como erro. De
hora em hora, a API também avisa no log quando 20 celulares ou mais
receberam SMS e menos de 30% confirmaram o código.

### `POST /v1/verifications/{id}/confirmation`

```json
{ "code": "123456" }
```

Só para `purpose = app_login`. Na primeira confirmação de um celular ou
e-mail, cria a conta. Resposta `200`, com `Cache-Control: no-store`:

```json
{
  "access_token": "rdl_at_...",
  "access_expires_at": "2027-03-10T10:01:00Z",
  "refresh_token": "rdl_rt_...",
  "refresh_expires_at": "2027-06-08T09:01:00Z",
  "account": { "id": "5f1c...", "profile_complete": false }
}
```

O token de acesso vale 1 hora e o de renovação 90 dias. A API guarda só o
SHA-256 dos tokens e nunca os escreve no log. Cada conta tem até 5 sessões; a
6ª derruba a usada há mais tempo.

| HTTP | `error`                  | Quando                                                      |
| ---- | ------------------------ | ----------------------------------------------------------- |
| 400  | `invalid_request`        | JSON quebrado                                               |
| 415  | `unsupported_media_type` | o corpo não veio como `application/json`                    |
| 422  | `invalid_code`           | o código não tem 6 números (não gasta tentativa)            |
| 422  | `wrong_code`             | código errado (vem com `attempts_remaining`)                |
| 410  | `code_expired`           | passaram os 10 minutos                                      |
| 410  | `code_blocked`           | errou 5 vezes                                               |
| 410  | `code_replaced`          | já pediu um código mais novo                                |
| 410  | `code_used`              | o código já abriu uma sessão                                |
| 404  | `verification_not_found` | id que não existe, de outra finalidade ou cujo envio falhou |

### `POST /v1/sessions/refresh`

```json
{ "refresh_token": "rdl_rt_..." }
```

Não pede o token de acesso, que pode já ter vencido. Resposta `200` no mesmo
formato da confirmação, com um par novo: o token de renovação usado deixa de
valer. Se a resposta se perder, o app pode repetir o pedido com o token
antigo a qualquer hora, enquanto não usar o token de acesso do par novo: falta
de internet nunca derruba a sessão. Depois que o par novo foi usado, o token
antigo só renova nos 2 minutos da troca; mais tarde, derruba a sessão, porque
o app já recebeu a troca e só uma cópia roubada chegaria. Se o pedido
repetido com o token antigo trocou um par e esse par aparecer depois, duas
pontas tinham o antigo, e a sessão também cai (decisão 0020). O de renovação
ganha mais 90 dias sem uso, mas a sessão termina 1 ano depois do login.

O primeiro pedido com cada token de acesso grava `access_used_at` na sessão;
os outros só leem.

Os três `401` têm a mesma `message` ("Sua sessão terminou. Entre de novo com
o código."): ao recebê-los, o app apaga os tokens e volta para Entrar.

| HTTP | `error`                  | Quando                                                  |
| ---- | ------------------------ | ------------------------------------------------------- |
| 400  | `invalid_request`        | JSON quebrado                                           |
| 415  | `unsupported_media_type` | o corpo não veio como `application/json`                |
| 401  | `invalid_refresh_token`  | token desconhecido, inventado ou de duas trocas atrás   |
| 401  | `session_expired`        | 90 dias sem renovar, ou 1 ano desde o login             |
| 401  | `session_revoked`        | a sessão foi derrubada (saída, reuso do token, limite)  |
| 500  | `internal_error`         | falha do banco: o app tenta de novo e não sai da conta  |

### Rotas protegidas do app

Pedem o token de acesso no cabeçalho `Authorization: Bearer rdl_at_...`. Sem
ele, ou com um token vencido, revogado, de outro tipo (o de renovação, por
exemplo) ou desconhecido, a resposta é sempre a mesma: `401`, com o
cabeçalho `WWW-Authenticate: Bearer` e

```json
{ "error": "unauthorized", "message": "Entre de novo para continuar." }
```

Ao receber esse `401`, o app renova a sessão uma vez e repete o pedido. Se o
banco não responde, a API devolve `500 internal_error`, e não `401`, para o
app não sair da conta por uma falha do servidor.

### `DELETE /v1/sessions/current`

Sem corpo. Resposta `204`: a sessão é revogada (`logout`) e os dois tokens
dela deixam de valer na hora. As outras sessões da conta, em outros
aparelhos, continuam valendo. Um token que já não vale recebe o `401` das
rotas protegidas.

O app apaga os tokens mesmo que o pedido falhe por falta de rede: sair tem
que funcionar sem internet, e a sessão que ficou para trás vence sozinha.

### `GET /v1/me`

Resposta `200`, com `Cache-Control: no-store`:

```json
{
  "account": {
    "id": "5f1c...",
    "phone": "+5512991234567",
    "email": null,
    "profile_complete": true
  },
  "profile": {
    "full_name": "Ana Paula Ribeiro",
    "cpf_masked": "•••.982.247-••",
    "emergency_contact": {
      "name": "Marcos (irmão)",
      "phone": "+5512998765432"
    },
    "travel_mode": "walk",
    "updated_at": "2027-03-10T09:05:00Z"
  }
}
```

A conta nasce do destino que recebeu o código, então vem com `phone` (em
E.164) ou com `email`, e o outro é `null`. `profile` é `null` enquanto a
conta não tem perfil. Do CPF, só sai `cpf_masked`, aqui e no `PUT`: o
inteiro não volta nem para o dono da conta (decisão 0021). Um perfil que não
dá para ler (banco fora) responde `500 internal_error`, nunca `null`.

### `PUT /v1/me/profile`

```json
{
  "full_name": "Ana Paula Ribeiro",
  "cpf": "529.982.247-25",
  "emergency_contact": { "name": "Marcos (irmão)", "phone": "(12) 99876-5432" },
  "travel_mode": "walk"
}
```

Todos os campos são obrigatórios; `travel_mode` é `walk` ou `bike`. Troca o
perfil inteiro, no primeiro cadastro e na edição, e liga
`profile_complete`. Repetir o pedido dá no mesmo. Resposta `200` no formato
do `GET /v1/me`.

O CPF fica no banco só cifrado (AES-256-GCM, com a `CPF_KEY`) e mascarado.
Nada do perfil vai para o log.

| HTTP | `error`                  | Quando                                                       |
| ---- | ------------------------ | ------------------------------------------------------------ |
| 400  | `invalid_request`        | JSON quebrado                                                |
| 415  | `unsupported_media_type` | o corpo não veio como `application/json`                     |
| 422  | `invalid_profile`        | um ou mais campos errados, com uma mensagem cada em `fields` |

```json
{
  "error": "invalid_profile",
  "message": "Confira os campos marcados.",
  "fields": {
    "cpf": "Esse CPF não existe. Confira os números.",
    "emergency_contact.phone": "Use o celular de outra pessoa, não o seu."
  }
}
```

As regras e as mensagens de cada campo estão na
[especificação](../docs/cadastro/README.md#7-api).

### `GET /v1/route/package`

O pacote offline: rota, etapas, pontos de carimbo, apoios, os números de
emergência (193, 192 e 190) e os primeiros socorros num JSON só, para o app
usar na caminhada sem internet. Não precisa de login. Detalhes na
[especificação](../docs/pacote-offline/README.md).

```sh
curl -i --compressed localhost:8080/v1/route/package
# 200, ETag: W/"rota-da-luz-v1-defc9ea4e75d", Content-Encoding: gzip
curl -i -H 'If-None-Match: W/"rota-da-luz-v1-defc9ea4e75d"' localhost:8080/v1/route/package
# 304, sem corpo
```

| HTTP | `error`           | Quando                                                 |
| ---- | ----------------- | ------------------------------------------------------ |
| 200  |                   | primeira vez ou versão nova; gzip se o app aceita      |
| 304  |                   | o `If-None-Match` bate com o `ETag` da versão de agora |
| 404  | `route_not_found` | o banco não tem a rota: rode o `import-route`          |

O `ETag` junta a versão da rota (`routes.version`) e o começo do SHA-256 do
JSON: muda sozinho quando o banco ou o código mudam o pacote. Cada instância
monta o pacote uma vez por versão e guarda na memória; nos outros pedidos,
só lê a versão no banco. Com a rota provisória, o pacote tem 49 KB, 22 KB
com gzip.

Os números de emergência e os primeiros socorros ficam em
`internal/emergency/content.json`, embutido no binário. Para mudar um texto,
edite o arquivo e rode `go test ./internal/emergency/`: o teste confere as
regras (só 193, 192 e 190, nessa ordem; ícones que o app conhece; tamanho
dos textos), e a API não sobe com o arquivo errado.

O campo `map` diz qual é o mapa offline atual (endereço, tamanho, SHA-256,
zooms e atribuição), ou `null` quando a API subiu sem ele.

### `GET /v1/route/map`

O mapa offline do corredor da rota, o arquivo PMTiles de `ROUTE_TILES_FILE`
inteiro. Não precisa de login. Detalhes na
[especificação](../docs/mapa-offline/README.md).

```sh
curl -o mapa.pmtiles -D - localhost:8080/v1/route/map
# 200, ETag: "97a2e4cdafc4e527", Content-Type: application/vnd.pmtiles
curl -D - -o resto.bin -H 'Range: bytes=4000000-' -H 'If-Range: "97a2e4cdafc4e527"' localhost:8080/v1/route/map
# 206, do byte 4.000.000 até o fim
```

| HTTP | `error`         | Quando                                                         |
| ---- | --------------- | -------------------------------------------------------------- |
| 200  |                 | o arquivo inteiro (sem gzip: os tiles já vêm comprimidos)      |
| 206  |                 | com `Range`: o app retomando um download que caiu              |
| 304  |                 | o `If-None-Match` bate com o `ETag`                            |
| 404  | `map_not_found` | a API subiu sem `ROUTE_TILES_FILE`                             |
| 416  |                 | `Range` fora do arquivo                                        |

A resposta tem 10 minutos para sair, e não os 20 s das outras rotas, para
caber numa rede lenta. A API lê o arquivo uma vez ao subir (cabeçalho e
SHA-256); trocar o mapa é trocar o arquivo e reiniciar.

## Registro de pedidos

Cada pedido, menos o `/health`, vira uma linha JSON no log:

```json
{ "level": "INFO", "msg": "pedido", "method": "POST", "route": "POST /v1/verifications/{id}/confirmation", "status": 422, "duration_ms": 12, "network": "203.0.113.0/24" }
```

`route` é a rota, sem os ids; `network` é a rede de quem pediu (/24 no IPv4,
/48 no IPv6), nunca o IP inteiro. Corpo, token e destino do código nunca
entram (decisão 0016). Respostas `5xx` saem com `level: ERROR`.

Sinais de ataque para alertar no provedor de logs:

| Sinal                                                     | O que pode ser                     |
| --------------------------------------------------------- | ---------------------------------- |
| muitos `422` em `.../confirmation`                        | força bruta do código              |
| muitos `429` em `POST /v1/verifications`, ou muitos `201` | abuso de SMS (pumping)             |
| muitos `401` em `POST /v1/sessions/refresh`               | tokens roubados ou inventados      |
| `session_revoked` com aviso de reuso no log               | token de renovação copiado         |
| muitos `503` com `overloaded`                             | rajada ou ataque de negação        |

## Como a API está organizada

```
api/
  cmd/api/main.go          ponto de entrada: config, banco, migrações, enviadores e HTTP
  cmd/import-route/        comando que grava a rota (GPX + manifesto) no banco
  internal/
    config/                lê as variáveis de ambiente
    verification/          regras do código: destino, sorteio, HMAC, limites, envio e confirmação
    session/               tokens opacos, prazos, renovação e saída das sessões do app
    profile/               cadastro: regras dos campos, CPF cifrado e perfil
    emergency/             números de emergência e primeiros socorros do pacote (content.json)
    routemap/              abre e confere o arquivo do mapa offline (PMTiles)
    route/                 entrada do import-route (GPX, manifesto, simplificação, etapas, apoios
                           hipotéticos) e o pacote offline (polyline6, JSON, gzip, ETag e cache)
    postgres/              pool pgx, migrações e as tabelas verifications, accounts, sessions, profiles e da rota
    email/                 envio por SMTP (go-mail)
    sms/                   códigos via Zenvia ou simulação local
    httpapi/               rotas e servidor (desligamento gracioso)
  migrations/              migrações SQL do banco (goose), embutidas no binário
  data/rota-provisoria/    rota provisória: manifesto, GPX e o script que gerou o traçado
  data/mapa/               script que gera o mapa offline do corredor
  docker-compose.yml       PostgreSQL/PostGIS e Mailpit para desenvolvimento
  .env.example             modelo das variáveis de ambiente
```

O pacote se chama `httpapi` para não colidir com o `net/http`. As rotas
recebem o banco e os serviços por interfaces (`DBChecker`, `Codes`,
`AppSessions`, `Profiles`, `RoutePackages`, `RouteMap`), e o `verification.Service`, o `session.Service` e
o `profile.Service` recebem o repositório (e os enviadores) do mesmo jeito,
assim os testes usam falsos sem rede nem banco.

Uma tarefa dentro da API apaga a cada hora (LGPD):

- as verificações com mais de 24 horas;
- as sessões vencidas ou revogadas há mais de 30 dias;
- as contas sem uso há 2 anos, com o perfil e as sessões.

### Carimbos

`POST /v1/stamps` e `POST /v1/outbox` usam a sessão do app e recebem até 200
itens por pedido (256 KiB). Ambos aceitam carimbos; apenas a fila aceita
lotes mistos. Ver [contrato e assinatura do QR](../docs/carimbos/README.md).
Defina `STAMP_PUBLIC_KEY` com a chave pública Ed25519 da associação em base64.
Sem chave, os carimbos GPS e a digitação continuam disponíveis. Os pedidos
manuais aguardam revisão mesmo depois de aceitos pela fila.

### Simulação local do certificado

Dentro de `api/`, confira a [regra das nove cidades](../docs/certificado/README.md)
só com cenários fictícios. Cada ponto começa com um GPS validado. Troque o
cenário de uma ou mais cidades para ver quais passagens precisam de revisão:

```bash
go run ./cmd/preview-certificate -roseira=qr -aparecida=approved
go run ./cmd/preview-certificate -roseira=manual -aparecida=missing
go run ./cmd/preview-certificate -guararema=test -taubate=flagged -paraibuna=rejected
```

Só o primeiro exemplo fica apto para liberação automática. Em `approved` e
`rejected`, a decisão é sobre um carimbo, não sobre o certificado. O simulador
não se conecta ao banco nem à API, não cria pedidos e não emite documentos.

### Posição compartilhada na caminhada

Somente `POST /v1/outbox` aceita o item `position` da [caminhada](../docs/posicao/README.md),
inclusive em lote misto. Exige conta com cadastro completo, rota oficial,
UUID v7 da adesão e leitura recente. Só a última leitura da conta pode
aparecer no detalhe da ocorrência ativa vinculada, para quem a assumiu.
`POST /v1/walks/{id}/end` com JSON `{}` e token do app confirma com 204
o fim do compartilhamento. Sem encerramento, a leitura deixa de ser
consultável em 10 minutos. A rotina horária remove os dados vencidos.

## Equipe da associação

Inicie a API uma vez para aplicar as migrações. Em outro terminal Bash,
dentro de `api/`, carregue o mesmo ambiente. Use um endereço e um celular
de teste no desenvolvimento. A senha precisa ter pelo menos 12 caracteres.

```bash
set -a; source .env; set +a
read -rs -p 'Senha inicial: ' senha
printf '%s\n' "$senha" | go run ./cmd/admin create equipe@example.org 'Equipe local' +5512991234567
unset senha
```

Para substituir a senha, repita a leitura e passe o valor pela entrada
padrão para `go run ./cmd/admin password equipe@example.org`. Para
desativar, use `go run ./cmd/admin disable equipe@example.org`.
Ambas as ações encerram as sessões do usuário.

As rotas ficam sob `/v1/panel`. A [especificação de sessão](../docs/sessao/README.md)
descreve as duas etapas de entrada, a duração, os limites e a saída.
`GET /me` identifica o usuário. As escritas exigem JSON e o cabeçalho
`Origin` igual a `PANEL_ORIGIN` (padrão local `http://localhost:5173`).
No servidor, configure uma origem HTTPS explícita e publique o painel e
a API sob a mesma origem. O login usa o mesmo
[provedor de códigos](#sms-de-verificação) do app.

- `GET /overview` separa carimbos oficiais, testes e decisões de revisão.
- `GET /pilgrims?q=Ana&offset=0` busca por nome. A página tem 100 linhas
  e uma linha adicional indica que existe uma próxima página.
- `GET /pilgrims.csv?q=Ana` exporta o mesmo filtro sem paginação, em uma
  consulta consistente. CSV em UTF-8 com BOM e separador `;`, sem contatos,
  documentos ou IDs. A data de cadastro segue o horário de Brasília.
  São duas exportações simultâneas por instância e prazo de dois minutos.
  O painel só oferece o arquivo depois de receber a resposta inteira.
- `GET /points` lista os pontos. `PUT /points/{id}` recebe `lat`, `lon`,
  `radius` em metros e `version` da rota. A edição recalcula a posição no
  percurso e incrementa a versão do pacote na mesma transação. A distância
  máxima ao traçado é de 500 m. Um conflito exige recarregar os dados.
- `GET /reviews` mostra até 100 passagens pendentes por ordem de ocorrência.
  `POST /reviews/{id}` recebe `decision` (`approved` ou `rejected`) e `reason`.
  O banco preserva a primeira decisão, o autor, a data e o motivo. A revisão
  de um carimbo não emite um certificado e não torna oficial um teste.

## SOS do peregrino

As três rotas de [SOS](../docs/sos/README.md) exigem o token do app, mesmo
que o cadastro ainda esteja incompleto. Sem sessão, o app deve oferecer os
canais do aparelho. O pedido de ajuda não passa pela fila de carimbos.

- `POST /v1/sos` cria um alerta com `id` UUID v7 e `recorded_at` em UTC.
  A resposta traz `id`, `received_at`, `status` e `contact_status`. Reusar
  o mesmo identificador após perder a resposta devolve o estado atual
  (200) sem repetir o aviso ao contato. A primeira gravação retorna 201.
- `GET /v1/sos/{id}` consulta o estado da própria ocorrência.
- `PUT /v1/sos/{id}/position` recebe o objeto abaixo. No POST, os mesmos
  campos são opcionais. Substitua a data pela hora real da leitura.

```json
{
  "battery_pct": 38,
  "position": {
    "lat": -23.3861,
    "lon": -45.6625,
    "accuracy_m": 12,
    "recorded_at": "2026-12-13T12:00:00Z"
  }
}
```

O POST descarta medidas inválidas sem perder o alerta. O PUT exige uma
posição válida de até cinco minutos (422 se inválida). Uma atualização
aceita ou repetida retorna 204. Só a leitura mais nova altera a posição.
Uma ocorrência encerrada retorna 409 na atualização. Identificadores de
outra conta retornam 404. A rotina horária limpa as medidas após 24 horas
do encerramento e remove o registro após 30 dias.

Com `SMS_PROVIDER=mailpit` em desenvolvimento, uma cópia do aviso vai para
o Mailpit local e o estado fica `simulated`. Use apenas dados fictícios.
O simulador de console fica desativado para SOS para não expor localização
nos logs. Sem provedor ou em caso de falha, o estado é `failed`. Sem contato
cadastrado, é `no_contact`. Uma tentativa ainda em curso aparece como
`pending`. O registro da ocorrência não confirma atendimento nem entrega
de SMS. O provedor de códigos não recebe avisos de emergência:
o envio real ao contato pela API ainda não está habilitado.

Para reproduzir o fluxo da API, configure `TEST_DATABASE_URL` em um banco
de teste com PostGIS e rode `go test ./cmd/api -run '^TestSOSLocal$' -count=1`.
O teste abre um servidor HTTP local e simula o código e o aviso em memória.
