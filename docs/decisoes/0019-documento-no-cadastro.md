# 0019. O cadastro pede CPF ou passaporte, guardado cifrado

- **Estado:** aceita
- **Data:** 2026-11-28
- **Vale para:** app/, painel/, api/
- **Origem:** issue #26 (F1.4), escolha do Guilherme em 2026-11-28;
  `docs/cadastro/README.md`, seção 2

## Contexto

O desenho do cadastro pede "CPF ou passaporte", e o painel mostra o
documento mascarado na Ocorrência e busca por ele na lista de peregrinos. A
issue pedia para decidir se o cadastro pede CPF, já que a LGPD pede o mínimo
necessário ([decisão 0016](0016-dados-pessoais-lgpd.md)). Sem o documento, a
equipe só teria o nome e o celular para confirmar quem é a pessoa numa
ocorrência ou numa revisão de certificado.

## Decisão

- O cadastro pede, obrigatório, **CPF ou passaporte**, e a pessoa escolhe
  qual na tela. CPF: 11 números, com os dígitos verificadores conferidos, e
  os 11 iguais recusados. Passaporte: de 6 a 9 letras e números.
- O número fica **cifrado no banco** com AES-256-GCM, chave em
  `DOCUMENT_KEY`, nonce sorteado a cada gravação e o id da conta como dado
  associado. Ao lado fica uma forma mascarada (`•••.982.247-••`).
- A equipe do painel vê só a forma mascarada. O número inteiro só volta para
  o dono da conta.
- O documento não vai para o log (nem mascarado), para a exportação nem para
  o certificado, e não é único entre contas.

## Consequências

- Mais uma chave para guardar e nunca perder: sem a `DOCUMENT_KEY`, os
  documentos guardados não abrem. Em produção, a API não sobe sem ela.
- Um vazamento do banco ou de um backup não mostra o CPF em texto.
- O peregrino preenche um campo a mais; quem é de fora usa o passaporte.
- A tela de cadastro ganha o seletor "CPF | Passaporte", porque há
  passaportes só com números.

## Como conferir

- CPF ou passaporte em texto numa tabela, num log, numa exportação ou numa
  resposta para o painel contraria esta decisão.
- Tela do painel com o número inteiro, sem uma decisão nova, contraria esta
  decisão.
- Cadastro que aceita CPF com dígito verificador errado contraria esta
  decisão.
