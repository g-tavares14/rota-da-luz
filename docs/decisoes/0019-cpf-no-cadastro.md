# 0019. O cadastro pede o CPF, guardado cifrado

- **Estado:** substituída por 0021
- **Data:** 2026-11-28
- **Vale para:** app/, painel/, api/
- **Origem:** issue #26 (F1.4), escolha do Guilherme em 2026-11-28;
  `docs/cadastro/README.md`, seção 2

## Contexto

O desenho do cadastro pede "CPF ou passaporte", e o painel mostra o
documento mascarado na Ocorrência e busca por ele na lista de peregrinos. A
issue pedia para decidir se o cadastro pede CPF, já que a LGPD pede o mínimo
necessário ([decisão 0016](0016-dados-pessoais-lgpd.md)). Sem o CPF, a equipe
só teria o nome e o celular para confirmar quem é a pessoa numa ocorrência ou
numa revisão de certificado.

## Decisão

- O cadastro pede o **CPF**, obrigatório: 11 números, com os dígitos
  verificadores conferidos, e os 11 iguais recusados. Não aceita passaporte
  nem outro documento.
- O CPF fica **cifrado no banco** com AES-256-GCM, chave em `CPF_KEY`, nonce
  sorteado a cada gravação e o id da conta como dado associado. Ao lado fica
  uma forma mascarada (`•••.982.247-••`).
- A equipe do painel vê só a forma mascarada. O CPF inteiro só volta para o
  dono da conta.
- O CPF não vai para o log (nem mascarado), para a exportação nem para o
  certificado, e não é único entre contas.

## Consequências

- Quem não tem CPF não completa o cadastro. Estrangeiro pode tirar um CPF
  pela Receita Federal; se a associação receber muitos peregrinos de fora, uma
  decisão nova traz o passaporte.
- Mais uma chave para guardar e nunca perder: sem a `CPF_KEY`, os CPFs
  guardados não abrem. Em produção, a API não sobe sem ela.
- Um vazamento do banco ou de um backup não mostra o CPF em texto.
- O campo "CPF ou passaporte" da tela de cadastro vira só "CPF", com teclado
  numérico.

## Como conferir

- CPF em texto numa tabela, num log, numa exportação ou numa resposta para o
  painel contraria esta decisão.
- Tela do painel com o CPF inteiro, sem uma decisão nova, contraria esta
  decisão.
- Cadastro que aceita CPF com dígito verificador errado, ou passaporte,
  contraria esta decisão.
