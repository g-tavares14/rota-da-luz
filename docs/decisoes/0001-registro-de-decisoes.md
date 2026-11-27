# 0001. Registro de decisões

- **Estado:** aceita
- **Data:** 2026-11-27
- **Vale para:** todo o repositório
- **Origem:** pedido do Guilherme no projeto (2026-11-27)

## Contexto

As decisões do projeto estavam espalhadas entre as especificações em `docs/`,
as descrições dos PRs, o `CLAUDE.md` e as conversas. Quem chega (uma pessoa,
o Copilot revisando um PR ou uma sessão do Claude) não tinha um lugar só para
saber o que já foi decidido e por quê.

## Decisão

- Cada decisão importante do app vira um arquivo em `docs/decisoes/`, no
  formato ADR (Architecture Decision Record): `NNNN-assunto.md`, com estado,
  data, onde vale, origem, contexto, decisão, consequências e como conferir.
- O índice fica em `docs/decisoes/README.md`.
- Uma decisão aceita não é reescrita. Para mudar de ideia, cria-se uma nova
  que diz "substitui a NNNN", e a antiga passa a "substituída por NNNN".
- Decisão nova, ou mudança de uma aceita, entra no mesmo PR que a aplica, e
  esse PR espera a revisão do Guilherme (decisão 0005).
- O Copilot, como revisor dos PRs, lê este registro
  (`.github/copilot-instructions.md`).

## Consequências

- O histórico das decisões fica no repositório, junto com o código, e muda
  por PR como o resto.
- A conferência é feita na revisão do PR (pessoa e Copilot), não por uma
  checagem automática.

## Como conferir

- Um PR que muda uma decisão sem atualizar o registro contraria esta
  decisão.
- Uma decisão aceita reescrita, em vez de substituída por uma nova,
  contraria esta decisão.
