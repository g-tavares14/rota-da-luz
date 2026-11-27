# 0005. Especificação e UML antes de codar, em PRs pequenos

- **Estado:** aceita
- **Data:** 2026-11-25
- **Vale para:** todo o repositório
- **Origem:** pedido do Guilherme (2026-11-23 e 2026-11-25); PRs #14 e #19

## Contexto

O Guilherme quer revisar o comportamento de cada funcionalidade antes de ela
virar código, e ler cada entrega sem precisar de horas.

## Decisão

- Antes de implementar uma funcionalidade de backend, escreve-se a
  especificação e os diagramas (Mermaid) em `docs/<assunto>/README.md` e
  `diagramas.md`, num PR só de documentação.
- PR de especificação ou de decisão espera a revisão do Guilherme; não entra
  pelo merge automático.
- Toda mudança entra em PRs pequenos, um assunto por vez, com CI e SonarQube
  verdes.
- Quando a implementação decide algo que a especificação não dizia, a
  especificação ganha essa decisão no mesmo PR.

## Consequências

- A especificação é a fonte do comportamento: código que discorda dela é bug
  ou precisa mudar a especificação junto.

## Como conferir

- PR que implementa funcionalidade nova na `api/` sem especificação em
  `docs/` contraria esta decisão.
- PR que muda um comportamento descrito em `docs/` sem atualizar o documento
  contraria esta decisão.
