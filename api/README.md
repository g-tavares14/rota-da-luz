# API da Rota da Luz

API em Go para o app do peregrino e o painel da associação, com PostgreSQL +
PostGIS. Por enquanto só tem o esqueleto: configuração, conexão com o banco e
a rota de saúde. A verificação por código (SMS/e-mail) entra na próxima
entrega.

Usa só a biblioteca padrão para HTTP (`net/http`), `pgx` v5 para o banco e
`log/slog` com logs em JSON.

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
```

Ctrl+C desliga a API com calma: ela para de aceitar conexões e espera as
requisições em andamento terminarem. `docker compose down` para os serviços
(os dados ficam nos volumes; `docker compose down -v` apaga tudo).

| Serviço | Endereço                           | Para quê                            |
| ------- | ---------------------------------- | ----------------------------------- |
| API     | http://localhost:8080              | a própria API                       |
| `db`    | localhost:5432                     | PostgreSQL 17 + PostGIS 3.5         |
| `mail`  | http://localhost:8025 (SMTP: 1025) | Mailpit, caixa falsa com os e-mails |

## Variáveis de ambiente

| Variável       | Padrão        | O que é                                    |
| -------------- | ------------- | ------------------------------------------ |
| `APP_ENV`      | `development` | `development` ou `production`              |
| `PORT`         | `8080`        | porta HTTP da API                          |
| `DATABASE_URL` | (obrigatória) | conexão com o PostgreSQL, `postgres://...` |

## Testes e checagens

```sh
go test ./...                        # testes (não precisam do banco)
go vet ./...                         # análise estática
gofmt -l .                           # lista arquivos fora do formato
```

## Rotas

| Método e endereço | O que faz                                                             |
| ----------------- | --------------------------------------------------------------------- |
| `GET /health`     | 200 `{"status":"ok","database":"ok"}`, ou 503 se o banco não responde |

## Como a API está organizada

```
api/
  cmd/api/main.go          ponto de entrada: lê a config, conecta no banco e sobe o HTTP
  internal/
    config/                lê as variáveis de ambiente
    postgres/              pool de conexões pgx e Ping inicial
    httpapi/               rotas e servidor (desligamento gracioso)
  migrations/              migrações SQL do banco (ainda vazia)
  docker-compose.yml       PostgreSQL/PostGIS e Mailpit para desenvolvimento
  .env.example             modelo das variáveis de ambiente
```

O pacote se chama `httpapi` para não colidir com o `net/http`. A rota
`/health` recebe o banco pela interface `DBChecker`, assim os testes usam um
banco falso.
