# 0008. Visual para sol forte e leitura fácil

- **Estado:** aceita
- **Data:** 2026-11-19
- **Vale para:** app/, painel/
- **Origem:** canvas de design (2026-11-19); PRs #1 e #4

## Contexto

O peregrino lê o celular andando, no sol, cansado, às vezes de luva ou com a
mão suada.

## Decisão

- Duas paletas: **Sol** (padrão) e **Noite** (fundo preto). No app, as telas
  usam `PaletaRota.of(context)`; no painel, as variáveis de
  `painel/src/tema/base.css`.
- **Vermelho só para SOS e emergência.** Laranja para alertas, sempre com
  texto preto.
- **Cor nunca sozinha:** sempre com ícone ou texto.
- Texto com contraste AAA (7:1), conferido pelos testes de tema.
- Fonte Atkinson Hyperlegible Next (Mono para códigos, CPF e telefone),
  embutida.
- Bordas de 3 dp e alvos de toque de no mínimo 56 dp.

## Consequências

- Cor nova ou combinação nova entra no tema e no teste de contraste, não
  direto na tela.

## Como conferir

- Vermelho fora de SOS e emergência contraria esta decisão.
- Estado mostrado só por cor, sem ícone ou texto, contraria esta decisão.
- Alvo de toque menor que 56 dp no app contraria esta decisão.
