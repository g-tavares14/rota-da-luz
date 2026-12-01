# 0024. Meta de escala (100 mil simultâneos) e contrato da fila de saída

- **Estado:** proposta
- **Data:** 2026-11-30
- **Vale para:** api/, app/
- **Origem:** revisão de escala do backend de 2026-11-30; complementa as decisões [0007](0007-offline-primeiro.md), [0012](0012-tokens-opacos.md), [0022](0022-orcamento-de-sms.md) e [0023](0023-limites-dos-codigos.md)

## Contexto

A [decisão 0012](0012-tokens-opacos.md) partiu de um volume de "centenas de peregrinos por mês". Na meta de escala revisada, o app precisa aguentar **até 100 mil peregrinos simultâneos**, incluindo o pior caso na estrada: milhares de aparelhos voltando de zonas sem sinal ao mesmo tempo, com o token de acesso vencido e eventos acumulados na fila local (outbox).

Nesse patamar:

- No uso contínuo, 100 mil pessoas ativas geram cerca de 60 escritas/s de sessão, bem abaixo da capacidade de Go + PostgreSQL.
- Na volta do sinal, o risco real é a rajada simultânea: envio item a item multiplicaria o tráfego em dezenas de vezes, lentidão em SMS/SMTP travaria rotas rápidas se dividissem o mesmo limite de concorrência, e o orçamento global de SMS da [decisão 0022](0022-orcamento-de-sms.md) (200/h e 1.000/dia) esgotaria em minutos num pico de novos acessos.

## Decisão

- **Meta operacional:** a API é dimensionada para até **100 mil peregrinos ativos simultâneos**, com reconexão em rajada espalhada no app (jitter/backoff) e rejeição rápida (`503 overloaded` com `Retry-After`) acima do limite por instância.
- **Isolamento de carga:** `POST /v1/verifications` (que depende de provedor externo de SMS/SMTP) usa limite de concorrência separado das rotas rápidas autenticadas. A futura rota de **SOS** fica fora do corte de sobrecarga (`limitInFlight`).
- **Pool e prazos:** cada instância da API usa pool padrão de 32 conexões ao PostgreSQL (ajustável por `pool_max_conns`) e prazo de contexto explícito em toda consulta ao banco; acima de várias instâncias, entra PgBouncer em modo transação.
- **Contrato da fila de saída (outbox)** para as futuras rotas de carimbos e posição:
  - Envio em **lote de até 200 itens por pedido**, gravados em lote no banco.
  - Cada item carrega um **UUID v7** gerado no celular como chave de idempotência (`ON CONFLICT DO NOTHING`), e a resposta devolve o resultado item a item.
  - O app respeita o cabeçalho `Retry-After` de `503`/`429` somado a jitter aleatório.
  - **SOS** vai em rota própria prioritária, fora da fila em lote e fora do corte de sobrecarga.
- **Tetos de SMS e IP antes de escalar:** antes de abrir para eventos com dezenas de milhares de logins no mesmo dia, os limites da [decisão 0022](0022-orcamento-de-sms.md) (200 SMS/h, 1.000/dia) e o teto por IPv4 da [decisão 0023](0023-limites-dos-codigos.md) (100/h em CGNAT) devem ser revisados por uma decisão dedicada junto de prova de app legítimo (Play Integrity / App Attest).

## Consequências

- A arquitetura continua em Go + PostgreSQL com tokens opacos ([decisão 0012](0012-tokens-opacos.md)): as medições mostraram que a leitura por índice não é gargalo e não justifica trocar por JWT nem atrasar revogação.
- Os limites de SMS da decisão 0022 permanecem conservadores até o provedor de produção e a prova de app legítimo entrarem, evitando conta surpresa durante o desenvolvimento.
- Toda nova rota de sincronização offline precisa nascer já em lote e idempotente, evitando reescritas quando o volume subir.

## Como conferir

- Nova rota de carimbos ou posições que aceite apenas um item por pedido, ou sem chave de idempotência por item, contraria esta decisão.
- Rota de SOS colocada atrás do mesmo `limitInFlight` das rotas comuns contraria esta decisão.
- Consulta nova ao PostgreSQL sem prazo de contexto (ou nova tarefa horária em `cmd/api` sem `postgres.TryWithLock`) contraria esta decisão.
