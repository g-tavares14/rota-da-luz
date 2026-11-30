# 0021. O CPF entra na API e não sai inteiro

- **Estado:** aceita
- **Data:** 2026-11-30
- **Vale para:** app/, painel/, api/
- **Origem:** achado M3 da revisão de segurança de 2026-11-30; substitui a
  [0019](0019-cpf-no-cadastro.md)

## Contexto

A [decisão 0019](0019-cpf-no-cadastro.md) fez o cadastro pedir o CPF, cifrado
no banco, e deixou o CPF inteiro voltar para o dono da conta em
`GET /v1/me` e `PUT /v1/me/profile`. "Dono" quer dizer qualquer sessão
válida: um token roubado, ou uma conta tomada por quem adivinhou o código,
entrega o CPF inteiro. Nenhuma tela do app mostra o CPF inteiro; só a edição
do perfil, que ainda não existe, usaria.

## Decisão

Tudo da 0019 continua valendo, menos o retorno do CPF inteiro:

- O cadastro pede o **CPF**, obrigatório: 11 números, com os dígitos
  verificadores conferidos, e os 11 iguais recusados. Não aceita passaporte
  nem outro documento.
- O CPF fica **cifrado no banco** com AES-256-GCM, chave em `CPF_KEY`, nonce
  sorteado a cada gravação e o id da conta como dado associado. Ao lado fica
  uma forma mascarada (`•••.982.247-••`).
- **Nenhuma resposta da API traz o CPF inteiro**, nem para o dono da conta:
  só `cpf_masked`. O app guarda só a forma mascarada.
- A equipe do painel vê só a forma mascarada.
- O CPF não vai para o log (nem mascarado), para a exportação nem para o
  certificado, e não é único entre contas.

## Consequências

- Token roubado ou conta tomada não entrega mais o CPF.
- Editar o perfil pede o CPF de novo (o `PUT` troca o perfil inteiro).
- A API não abre mais o CPF guardado em nenhuma rota; a `CPF_KEY` continua
  obrigatória para gravar, e para abrir se um dia uma decisão nova pedir.
- O resto das consequências da 0019 continua: quem não tem CPF não completa o
  cadastro, a `CPF_KEY` não pode se perder, e um vazamento do banco não mostra
  o CPF em texto.

## Como conferir

- CPF inteiro numa resposta da API, numa tabela em texto, num log, numa
  exportação ou guardado no app contraria esta decisão.
- Tela do painel ou do app com o CPF inteiro, sem uma decisão nova, contraria
  esta decisão.
- Cadastro que aceita CPF com dígito verificador errado, ou passaporte,
  contraria esta decisão.
