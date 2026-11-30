# 0020. Reuso do token de renovação detectado no pedido repetido

- **Estado:** aceita
- **Data:** 2026-11-30
- **Vale para:** api/
- **Origem:** achado M4 da revisão de segurança de 2026-11-30; complementa a
  [0013](0013-sem-internet-nao-derruba-a-sessao.md), sem substituí-la

## Contexto

A [decisão 0013](0013-sem-internet-nao-derruba-a-sessao.md) deixa o token de
renovação anterior renovar enquanto o par novo não foi usado, para a falta de
sinal nunca tirar o peregrino da conta. O pedido repetido (`RefreshRetry`)
troca o par atual por outro. Se quem mandou o anterior foi alguém com uma
cópia, o app legítimo fica com o par trocado, recebe
`401 invalid_refresh_token` na renovação seguinte e sai da conta, e o
atacante fica com a sessão sem que nada seja registrado.

## Decisão

- O pedido repetido guarda o hash do token de renovação que ele tirou do lugar
  (`orphaned_refresh_hash`).
- Se esse token aparecer depois numa renovação, duas pontas tinham o token
  anterior: a sessão é revogada com `refresh_reuse` e a resposta é
  `401 session_revoked`, como no reuso depois da folga.
- O resto da 0013 continua igual: o anterior ainda renova a qualquer hora
  enquanto o par novo não foi usado.

## Consequências

- O atacante que usou a cópia antes do app perde a sessão assim que o app
  aparece, e o log registra o reuso.
- O peregrino sai da conta do mesmo jeito que hoje nesse caso (antes era
  `invalid_refresh_token`, agora é `session_revoked`); o app já trata os dois
  como fim da sessão.
- Só o último token tirado do lugar fica guardado: um terceiro pedido
  repetido esquece o primeiro.

## Como conferir

- Renovação com o hash de `orphaned_refresh_hash` que não revoga a sessão
  contraria esta decisão.
- `RefreshRetry` que não grava o par tirado do lugar contraria esta decisão.
