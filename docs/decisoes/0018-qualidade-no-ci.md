# 0018. Qualidade barrada no PR

- **Estado:** aceita
- **Data:** 2026-11-25
- **Vale para:** todo o repositório
- **Origem:** PR #15; `CLAUDE.md`

## Contexto

Várias sessões do Claude trabalham em paralelo e algumas fazem o merge
sozinhas quando o CI fica verde.

## Decisão

- A `main` é protegida: toda mudança entra por PR, com CI e o quality gate do
  SonarQube Cloud verdes.
- Cada parte tem as próprias checagens (`.github/workflows/`): formatação,
  análise estática e testes. Uma regra só é desligada por falso positivo, com
  o motivo escrito na configuração do linter.
- Actions de terceiros fixadas por SHA; `npm ci --ignore-scripts`,
  `flutter pub get --enforce-lockfile`, ferramentas com versão fixa.
- Dependabot semanal, com PRs agrupados.
- Nunca commitar `.env` nem tokens.
- Issue do SonarQube só vira falso positivo ou aceito com o OK do Guilherme.

## Consequências

- O hook `Stop` do Claude Code roda as mesmas checagens antes de uma tarefa
  terminar.

## Como conferir

- PR que desliga uma checagem, um linter ou um passo do CI para passar
  contraria esta decisão.
- Action nova sem SHA fixo contraria esta decisão.
