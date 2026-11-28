# 0002. Stack do app e da API

- **Estado:** aceita
- **Data:** 2026-11-19
- **Vale para:** app/, api/
- **Origem:** whiteboard do projeto (2026-11-19); PRs #1 e #15

## Contexto

O app precisa funcionar na rota sem sinal, em Android e iOS, com uma equipe
pequena e sem orçamento para serviços pagos.

## Decisão

- **App:** Flutter (Android e iOS), com SQLite e uma fila outbox para o que
  sai do celular, mapa offline (PMTiles + o GPX da associação) e geofence
  nativa para os carimbos. Navegação com `go_router`. No Flutter 3.50 o
  Material vem do pacote `material_ui`.
- **API:** Go em camadas (`httpapi` → serviço → `postgres`), com PostgreSQL e
  PostGIS. Migrações com `goose`. Só a biblioteca padrão e poucas
  dependências.
- **Ferramentas gratuitas:** linters nativos de cada parte, SonarQube Cloud
  e Dependabot.

## Consequências

- Regras de negócio da API ficam no pacote do serviço (ex.:
  `session.Policy`), sem banco, para testar sem PostgreSQL. O handler HTTP
  só traduz pedido e resposta.
- Dependência nova pesada (framework web, ORM) precisa de uma decisão nova.

## Como conferir

- Um handler em `api/internal/httpapi` com SQL ou regra de negócio dentro
  contraria esta decisão.
- ORM (`gorm`, `ent`) ou framework web (`gin`, `echo`, `fiber`) na `api/` sem
  decisão nova contraria esta decisão.
