# 0009. O SOS está sempre à mão

- **Estado:** aceita
- **Data:** 2026-11-19
- **Vale para:** app/, painel/, api/
- **Origem:** requisitos da v1; especificação da sessão (`docs/sessao/`, 3.4)

## Contexto

Segurança do peregrino é um dos quatro objetivos da v1. A rota é em São
Paulo, Brasil.

## Decisão

- O botão SOS fica no meio da barra de abas e abre por cima de qualquer
  tela. Pede para segurar 3 s, para não disparar sem querer.
- Os números de emergência são os do Brasil: **193** (Bombeiros), **192**
  (SAMU) e **190** (Polícia).
- O SOS e os números aparecem sempre, com ou sem internet, com ou sem
  sessão. Nada no login, na renovação do token ou no cadastro esconde ou
  trava o botão.
- No painel, enquanto houver uma ocorrência aberta, a faixa vermelha aparece
  no topo de todas as páginas.

## Consequências

- Como o alerta chega à associação sem sessão válida será definido na
  especificação do SOS.

## Como conferir

- Fluxo que esconde ou desliga o SOS (tela cheia sem a barra, logout, sessão
  vencida, falta de rede) contraria esta decisão.
- Número de emergência diferente de 193, 192 e 190 contraria esta decisão.
