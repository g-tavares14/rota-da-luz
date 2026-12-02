# 0026. A API não migra para o Laravel Go enquanto ele for beta

- **Estado:** proposta
- **Data:** 2026-12-02
- **Vale para:** api/
- **Origem:** plano em [`docs/migracao-laravel-go/`](../migracao-laravel-go/README.md); complementa a 0002

## Contexto

O Laravel Go foi anunciado em 2026-12-02 como primeiro beta (0.x, com aviso
de mudanças que quebram antes da 1.0). Ele roda sobre o `net/http` e traz
rotas, validação, modelos, migrações, filas, agendador, e-mail e testes. A
fase 1 da API já está pronta com a biblioteca padrão, pgx e goose, e o que
ela tem de mais delicado (tokens opacos com renovação e reuso, código com
HMAC, limites no relógio do PostgreSQL, SMTP para o Mailpit, SMS por uma
interface própria) não vem pronto no framework.

## Decisão

- A `api/` continua como a 0002 descreve; a fase 1 não é migrada agora.
- O Laravel Go é reavaliado quando sair a 1.0, quando a fase 3 precisar de
  fila de jobs ou quando o login do painel (0014) for implementado.
- A reavaliação começa por um experimento numa branch que não entra na
  `main` (passo 1 do plano) e só depois vira uma decisão que substitui a
  0002 na parte da API.

## Consequências

- Nada muda no código, no CI nem no contrato HTTP.
- Fila, agendador e rastreamento continuam escritos por nós até a
  reavaliação.
- Se a migração vier depois da fase 8, as migrações do banco terão dados
  reais para levar junto, o que custa mais do que hoje.

## Como conferir

- `go.laravel.com/...` no `api/go.mod` sem uma decisão aceita que substitua
  esta contraria esta decisão.
- Experimento com o Laravel Go mergeado na `main` contraria esta decisão.
