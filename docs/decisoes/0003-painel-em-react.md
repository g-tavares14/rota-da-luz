# 0003. Painel web em React, separado do app

- **Estado:** aceita
- **Data:** 2026-11-24
- **Vale para:** painel/
- **Origem:** PR #4

## Contexto

A associação acompanha os SOS e revisa certificados num navegador. As páginas
do painel no canvas de design já estão em HTML e CSS.

## Decisão

- Painel em `painel/`, separado do app: React 19 + TypeScript, Vite e React
  Router, e não Flutter web.
- CSS Modules: cada página tem o próprio `.module.css` ao lado do `.tsx`.
  Cores como variáveis CSS em `painel/src/tema/base.css`.
- Mesmas fontes e paleta do app (decisão 0008).

## Consequências

- Tabelas, formulários e leitor de tela funcionam no DOM, e o painel segue o
  design quase ao pixel.
- Não há código compartilhado entre app e painel; as cores existem nos dois
  temas e os testes de contraste ficam dos dois lados.

## Como conferir

- Biblioteca de componentes ou de CSS (Tailwind, MUI, styled-components) sem
  decisão nova contraria esta decisão.
