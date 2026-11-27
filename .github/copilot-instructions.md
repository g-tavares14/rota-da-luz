# Instruções para o Copilot neste repositório

Rota da Luz: app de apoio aos peregrinos da Rota da Luz (Mogi das Cruzes a
Aparecida, SP). Monorepo com o app em Flutter (`app/`), o painel web em React

- TypeScript (`painel/`) e a API em Go com PostgreSQL (`api/`). O
  `CLAUDE.md` na raiz resume as regras de trabalho.

## Decisões do projeto

As decisões aceitas estão em `docs/decisoes/` (índice em
`docs/decisoes/README.md`). Ao revisar um PR, confira primeiro se ele segue
essas decisões; cada arquivo tem uma seção "Como conferir" com o que olhar.
Ao apontar uma violação, cite o número da decisão (ex.: "contraria a 0013").

As que mais aparecem em revisão:

- **0004:** na `api/`, todo nome no código em inglês (pacotes, tipos,
  funções, rotas, JSON, variáveis de ambiente). Comentários, logs, textos de
  tela e mensagens de erro em português do Brasil. No `app/` e no `painel/`,
  siga o estilo do arquivo (nomes em português).
- **0005:** funcionalidade nova de backend precisa de especificação em
  `docs/<assunto>/`; mudança de comportamento atualiza a especificação no
  mesmo PR.
- **0007 e 0013:** o app funciona sem internet, e falta de rede nunca tira o
  peregrino da conta. Erro interno da API é `500`, nunca `401`.
- **0008 e 0009:** vermelho só para SOS; cor nunca sozinha; o SOS e os
  números 193, 192 e 190 aparecem sempre.
- **0010 e 0012:** códigos e tokens com `crypto/rand`; no banco só HMAC ou
  SHA-256; tokens, códigos e dados pessoais nunca no log.
- **0015:** prazos pelo relógio do PostgreSQL, com transação e
  `SELECT ... FOR UPDATE` quando ler e gravar a mesma linha.

## O que não precisa comentar

Formatação, lint e cobertura já são barrados no CI (golangci-lint, oxlint,
Prettier, `flutter analyze`) e no SonarQube Cloud. Foque no que essas
ferramentas não veem: as decisões acima e se o comportamento bate com as
especificações de `docs/`.

## Mudança de decisão

Um PR que muda uma decisão precisa mudar o registro no mesmo PR (decisão
nova que substitui a antiga) e espera o rótulo `decisao-aprovada`.
