# Decisões do projeto

Histórico das principais decisões do Rota da Luz, no formato ADR
(Architecture Decision Record). Cada arquivo diz o que foi decidido, por quê,
onde vale e como conferir. O CI lê este registro em todo PR
([decisão 0001](0001-registro-de-decisoes.md)).

## Índice

| Nº   | Decisão                                                                                        | Estado | Data       |
| ---- | ---------------------------------------------------------------------------------------------- | ------ | ---------- |
| 0001 | [Registro de decisões, conferido no CI](0001-registro-de-decisoes.md)                          | aceita | 2026-11-27 |
| 0002 | [Stack do app e da API](0002-stack-do-app-e-da-api.md)                                         | aceita | 2026-11-19 |
| 0003 | [Painel web em React, separado do app](0003-painel-em-react.md)                                | aceita | 2026-11-24 |
| 0004 | [Idioma do código e dos textos](0004-idioma-do-codigo-e-dos-textos.md)                         | aceita | 2026-11-25 |
| 0005 | [Especificação e UML antes de codar, em PRs pequenos](0005-especificacao-antes-de-codar.md)    | aceita | 2026-11-25 |
| 0006 | [Telas primeiro, só visuais; depois o backend](0006-frontend-antes-do-backend.md)              | aceita | 2026-11-24 |
| 0007 | [O app funciona sem internet](0007-offline-primeiro.md)                                        | aceita | 2026-11-19 |
| 0008 | [Visual para sol forte e leitura fácil](0008-visual-para-sol-forte.md)                         | aceita | 2026-11-19 |
| 0009 | [O SOS está sempre à mão](0009-sos-sempre-disponivel.md)                                       | aceita | 2026-11-19 |
| 0010 | [Entrar com código por SMS ou e-mail](0010-verificacao-por-codigo.md)                          | aceita | 2026-11-25 |
| 0011 | [Envio dos códigos no MVP](0011-envio-de-codigos.md)                                           | aceita | 2026-11-25 |
| 0012 | [Tokens opacos, não JWT](0012-tokens-opacos.md)                                                | aceita | 2026-11-27 |
| 0013 | [Falta de internet nunca tira o peregrino da conta](0013-sem-internet-nao-derruba-a-sessao.md) | aceita | 2026-11-27 |
| 0014 | [Login do painel com senha e código por SMS](0014-login-do-painel.md)                          | aceita | 2026-11-27 |
| 0015 | [Prazos e corridas resolvidos no PostgreSQL](0015-banco-como-fonte-da-verdade.md)              | aceita | 2026-11-25 |
| 0016 | [Dados pessoais: guardar pouco e apagar cedo (LGPD)](0016-dados-pessoais-lgpd.md)              | aceita | 2026-11-25 |
| 0017 | [Antifraude dos carimbos vai para revisão manual](0017-antifraude-revisao-manual.md)           | aceita | 2026-11-19 |
| 0018 | [Qualidade barrada no PR](0018-qualidade-no-ci.md)                                             | aceita | 2026-11-25 |

## Como registrar uma decisão

1. Copie o [modelo](modelo.md) para `NNNN-assunto.md`, com o próximo número.
2. Preencha os campos e as quatro seções. Em "Como conferir", escreva o que
   um revisor (pessoa ou o Copilot, no PR e no CI) deve olhar num PR para
   saber se a decisão foi seguida.
3. Acrescente a linha no índice acima.
4. Abra o PR. Ele precisa do rótulo `decisao-aprovada`, que só o Guilherme
   põe, antes do merge.

## Como mudar uma decisão

Uma decisão aceita não é reescrita: o histórico é o motivo deste registro.

- Escreva uma decisão nova que diz, em "Origem", "substitui a NNNN".
- Na antiga, troque o estado para `substituída por NNNN` (no arquivo e no
  índice) e não mexa no resto.
- Correções de texto que não mudam a decisão (erro de digitação, link)
  podem ser feitas no próprio arquivo.

## Estados

| Estado                 | Quer dizer                                       |
| ---------------------- | ------------------------------------------------ |
| `proposta`             | em discussão; o CI ainda não cobra               |
| `aceita`               | vale; o CI cobra                                 |
| `substituída por NNNN` | não vale mais; a NNNN diz o que mudou            |
| `abandonada`           | foi proposta e descartada; fica para o histórico |

## O que o CI confere

| Passo                                                        | O que faz                                                                                        |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| Registro (`.github/scripts/checar_registro.py`)              | formato de cada decisão e índice em dia                                                          |
| Lint da API (`api/.golangci.yml`)                            | `asciicheck` (nomes sem acento) e `depguard` (JWT, bcrypt, `math/rand` e Twilio Verify barrados) |
| Revisão das decisões (`.github/scripts/revisar_decisoes.py`) | o Copilot lê o diff do PR contra as decisões aceitas e falha se alguma for contrariada           |
| Aprovação (`.github/workflows/decisoes-aprovacao.yml`)       | PR que mexe neste registro precisa do rótulo `decisao-aprovada`                                  |
