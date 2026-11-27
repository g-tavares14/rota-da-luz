# 0004. Idioma do código e dos textos

- **Estado:** aceita
- **Data:** 2026-11-25
- **Vale para:** todo o repositório
- **Origem:** pedido do Guilherme na revisão da API (2026-11-25); `CLAUDE.md`

## Contexto

O app é para peregrinos brasileiros e a equipe fala português, mas a API vai
ser lida por quem integrar com ela.

## Decisão

- **Textos que a pessoa vê** (telas, mensagens de erro da API, avisos, SMS e
  e-mail) em português do Brasil.
- **Comentários, mensagens de log, commits e PRs** em português.
- **Na `api/`**, todo nome no código em inglês: pacotes, tipos, funções,
  variáveis, campos, arquivos, rotas, campos e valores do JSON, tabelas e
  variáveis de ambiente.
- **No `app/` e no `painel/`**, o código já usa nomes em português; segue-se
  o estilo do arquivo.

## Consequências

- As especificações em `docs/` podem descrever em português, mas mostram os
  nomes da API como ficam no código (ex.: a tabela de correspondência em
  `docs/verificacao-por-codigo/`).
- Ponto em aberto: se o app e o painel também passam a nomes em inglês. Até
  uma decisão nova, vale o estilo do arquivo.

## Como conferir

- O `asciicheck` do golangci-lint barra nomes com acento na `api/`.
- Nome em português na `api/` (ex.: `func EnviarCodigo`, campo JSON
  `"destino"`, rota `/v1/verificacoes`) contraria esta decisão.
- Texto de tela, mensagem de erro para o app ou log em inglês contraria esta
  decisão.
