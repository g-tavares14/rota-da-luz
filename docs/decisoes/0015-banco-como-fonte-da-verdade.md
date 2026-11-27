# 0015. Prazos e corridas resolvidos no PostgreSQL

- **Estado:** aceita
- **Data:** 2026-11-25
- **Vale para:** api/
- **Origem:** PRs #14, #18, #19 e #88

## Contexto

Várias instâncias da API e pedidos repetidos pela rede ruim podem disputar a
mesma linha (código, sessão, limite).

## Decisão

- Todo prazo é medido pelo relógio do PostgreSQL (`now()` ou
  `clock_timestamp()` depois das travas), nunca pelo relógio da API.
- Confirmação de código, renovação de sessão e limites rodam numa transação
  com `SELECT ... FOR UPDATE` ou trava equivalente.
- Os prazos ficam no código, não em variáveis de ambiente.
- Testes do banco rodam com `TEST_DATABASE_URL`; sem ela, são pulados.

## Consequências

- A regra de negócio (ex.: `session.Policy`) recebe a hora lida do banco e
  fica testável sem PostgreSQL.

## Como conferir

- `time.Now()` usado para decidir se um código ou sessão venceu contraria
  esta decisão.
- Ler, decidir e gravar a mesma linha sem transação e trava contraria esta
  decisão.
