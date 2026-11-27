# 0001. Registro de decisões, conferido no CI

- **Estado:** aceita
- **Data:** 2026-11-27
- **Vale para:** todo o repositório
- **Origem:** pedido do Guilherme no projeto (2026-11-27)

## Contexto

As decisões do projeto estavam espalhadas entre as especificações em `docs/`,
as descrições dos PRs, o `CLAUDE.md` e as conversas. O SonarQube e os linters
pegam erros gerais de código, mas não sabem o que o projeto decidiu, e o
Copilot comenta sem bloquear o merge.

## Decisão

- Cada decisão importante do app vira um arquivo em `docs/decisoes/`, no
  formato ADR (Architecture Decision Record): `NNNN-assunto.md`, com estado,
  data, onde vale, origem, contexto, decisão, consequências e como conferir.
- O índice fica em `docs/decisoes/README.md`.
- Uma decisão aceita não é reescrita. Para mudar de ideia, cria-se uma nova
  que diz "substitui a NNNN", e a antiga passa a "substituída por NNNN".
- O CI confere as decisões em três camadas:
  1. **Regras objetivas** viram lint (`api/.golangci.yml` e as checagens de
     cada parte).
  2. **Regras de julgamento** passam por uma revisão com o GitHub Copilot
     (Copilot CLI em `.github/workflows/decisoes.yml`), que lê o diff do PR
     contra este registro e falha se o PR contraria uma decisão aceita.
  3. **Mudança no registro** só entra com o OK do Guilherme: um PR que mexe
     em `docs/decisoes/` precisa do rótulo `decisao-aprovada`.
- O Copilot continua como revisor e lê o mesmo registro
  (`.github/copilot-instructions.md`).

## Consequências

- Quem abre um PR que muda uma decisão precisa mudar o registro no mesmo PR,
  e esse PR espera o Guilherme.
- A revisão gasta o uso incluído na assinatura do Copilot do Guilherme, por
  um token fine-grained dele com a permissão "Copilot Requests" (segredo
  `COPILOT_GITHUB_TOKEN`). Sem o segredo, o passo avisa e não bloqueia.
- A revisão por IA pode errar. Um falso positivo se resolve deixando a
  decisão mais clara aqui, não desligando o passo.

## Como conferir

- `python3 .github/scripts/checar_registro.py` confere o formato de cada
  decisão e se o índice está em dia.
- Um PR que muda uma decisão sem atualizar o registro é uma violação.
