# Fila de saída: diagramas UML

Diagramas da [especificação](README.md), em Mermaid (o GitHub desenha na
própria página). Rotas, campos e tabelas em inglês, como na `api/`.

Os fluxos abaixo descrevem os itens persistentes (carimbos).
Para a pendência única em memória da caminhada, veja os
[diagramas de posição](../posicao/diagramas.md).

1. [Sequência: a volta do sinal](#1-sequência-a-volta-do-sinal)
2. [Estados de um item](#2-estados-de-um-item)
3. [Tabela no SQLite do app](#3-tabela-no-sqlite-do-app)

## 1. Sequência: a volta do sinal

```mermaid
sequenceDiagram
  autonumber
  participant App as App
  participant F as Fila (SQLite)
  participant C as ClienteDaSessao
  participant H as API: POST /v1/outbox
  participant DB as PostgreSQL

  App->>App: sinal voltou
  App->>App: espera aleatória de 0 a 120 s
  App->>F: até 200 itens prontos da conta, carimbos primeiro, mais novos primeiro
  F-->>App: itens
  App->>C: post /v1/outbox {items}
  opt token de acesso vencido
    C->>C: renova uma vez (POST /v1/sessions/refresh)
  end
  C->>H: POST /v1/outbox
  H->>DB: INSERT ... ON CONFLICT (account_id, id) DO NOTHING
  DB-->>H: ids gravados
  H-->>C: 200 {results}
  C-->>App: results
  App->>F: apaga accepted e duplicate, marca rejected
  alt ainda há itens prontos
    App->>F: próximo lote
  else 503 com Retry-After, 5xx ou sem resposta
    App->>F: next_try_at = agora + espera com jitter
  end
```

## 2. Estados de um item

```mermaid
stateDiagram-v2
  [*] --> pending: item gravado (UUID v7)
  pending --> enviando: entra num lote
  enviando --> [*]: accepted ou duplicate
  enviando --> rejected: rejected (error)
  enviando --> pending: falha passageira, next_try_at com jitter
  pending --> [*]: mais de 30 dias
  rejected --> [*]: mais de 30 dias
```

`enviando` não é gravado: se o app fechar no meio do envio, o item continua
`pending` e vai de novo com o mesmo id.

## 3. Tabela no SQLite do app

```mermaid
erDiagram
  outbox {
    TEXT id PK "UUID v7, chave de idempotência"
    TEXT account_id "conta que criou"
    TEXT type "stamp | position"
    INTEGER priority "1 carimbo, 2 posição"
    TEXT data "JSON do tipo"
    INTEGER recorded_at "ms UTC"
    INTEGER attempts
    INTEGER next_try_at "ms UTC, 0 = já"
    TEXT state "pending | rejected"
    TEXT error "código da API"
  }
```

Índice `outbox_ready` em `(state, account_id, priority, next_try_at)`.
