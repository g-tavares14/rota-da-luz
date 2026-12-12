# Decisões do projeto

Histórico das principais decisões do Rota da Luz, no formato ADR
(Architecture Decision Record). Cada arquivo diz o que foi decidido, por quê,
onde vale e como conferir. Quem revisa um PR usa este registro
([decisão 0001](0001-registro-de-decisoes.md)).

## Índice

| Nº   | Decisão                                                                                        | Estado               | Data       |
| ---- | ---------------------------------------------------------------------------------------------- | -------------------- | ---------- |
| 0001 | [Registro de decisões](0001-registro-de-decisoes.md)                                           | aceita               | 2026-11-27 |
| 0002 | [Stack do app e da API](0002-stack-do-app-e-da-api.md)                                         | aceita               | 2026-11-19 |
| 0003 | [Painel web em React, separado do app](0003-painel-em-react.md)                                | aceita               | 2026-11-24 |
| 0004 | [Idioma do código e dos textos](0004-idioma-do-codigo-e-dos-textos.md)                         | aceita               | 2026-11-25 |
| 0005 | [Especificação e UML antes de codar, em PRs pequenos](0005-especificacao-antes-de-codar.md)    | aceita               | 2026-11-25 |
| 0006 | [Telas primeiro, só visuais; depois o backend](0006-frontend-antes-do-backend.md)              | aceita               | 2026-11-24 |
| 0007 | [O app funciona sem internet](0007-offline-primeiro.md)                                        | aceita               | 2026-11-19 |
| 0008 | [Visual para sol forte e leitura fácil](0008-visual-para-sol-forte.md)                         | aceita               | 2026-11-19 |
| 0009 | [O SOS está sempre à mão](0009-sos-sempre-disponivel.md)                                       | aceita               | 2026-11-19 |
| 0010 | [Entrar com código por SMS ou e-mail](0010-verificacao-por-codigo.md)                          | substituída por 0023 | 2026-11-25 |
| 0011 | [Envio dos códigos no MVP](0011-envio-de-codigos.md)                                           | aceita               | 2026-11-25 |
| 0012 | [Tokens opacos, não JWT](0012-tokens-opacos.md)                                                | aceita               | 2026-11-27 |
| 0013 | [Falta de internet nunca tira o peregrino da conta](0013-sem-internet-nao-derruba-a-sessao.md) | aceita               | 2026-11-27 |
| 0014 | [Login do painel com senha e código por SMS](0014-login-do-painel.md)                          | aceita               | 2026-11-27 |
| 0015 | [Prazos e corridas resolvidos no PostgreSQL](0015-banco-como-fonte-da-verdade.md)              | aceita               | 2026-11-25 |
| 0016 | [Dados pessoais: guardar pouco e apagar cedo (LGPD)](0016-dados-pessoais-lgpd.md)              | aceita               | 2026-11-25 |
| 0017 | [Antifraude dos carimbos vai para revisão manual](0017-antifraude-revisao-manual.md)           | aceita               | 2026-11-19 |
| 0018 | [Qualidade barrada no PR](0018-qualidade-no-ci.md)                                             | aceita               | 2026-11-25 |
| 0019 | [O cadastro pede o CPF](0019-cpf-no-cadastro.md)                                               | substituída por 0021 | 2026-11-28 |
| 0020 | [Reuso detectado no pedido repetido](0020-reuso-no-pedido-repetido.md)                         | aceita               | 2026-11-30 |
| 0021 | [O CPF entra na API e não sai inteiro](0021-cpf-so-entra.md)                                   | aceita               | 2026-11-30 |
| 0022 | [Orçamento de SMS para a API inteira](0022-orcamento-de-sms.md)                                | aceita               | 2026-11-30 |
| 0023 | [Limites dos códigos por IP real, finalidade e erros](0023-limites-dos-codigos.md)             | aceita               | 2026-11-30 |
| 0024 | [Meta de escala (100 mil simultâneos) e contrato da fila de saída](0024-escala-e-fila-de-saida.md) | proposta         | 2026-11-30 |
| 0025 | [Cobertura mínima de 80% nos testes](0025-cobertura-minima.md)                                 | aceita               | 2026-12-01 |
| 0026 | [A API não migra para o Laravel Go enquanto ele for beta](0026-laravel-go-na-api.md)           | proposta             | 2026-12-02 |
| 0027 | [Rota provisória até os dados oficiais](0027-rota-provisoria.md)                               | aceita               | 2026-12-03 |
| 0028 | [Drift para o pacote offline](0028-drift.md) | proposta | 2026-12-11 |

## Como registrar uma decisão

1. Copie o [modelo](modelo.md) para `NNNN-assunto.md`, com o próximo número.
2. Preencha os campos e as quatro seções. Em "Como conferir", escreva o que
   quem revisa deve olhar num PR para
   saber se a decisão foi seguida.
3. Acrescente a linha no índice acima.
4. Abra o PR. Como toda decisão, ele espera a revisão do Guilherme.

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
| `proposta`             | em discussão; ainda não vale                     |
| `aceita`               | vale; a revisão dos PRs cobra                    |
| `substituída por NNNN` | não vale mais; a NNNN diz o que mudou            |
| `abandonada`           | foi proposta e descartada; fica para o histórico |
