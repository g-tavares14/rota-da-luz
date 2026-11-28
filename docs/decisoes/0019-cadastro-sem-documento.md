# 0019. O cadastro não pede documento

- **Estado:** proposta
- **Data:** 2026-11-28
- **Vale para:** app/, painel/, api/
- **Origem:** issue #26 (F1.4) e `docs/cadastro/README.md`, seção 2

## Contexto

O desenho do cadastro pede "CPF ou passaporte", e o painel mostra o
documento mascarado na Ocorrência e busca por ele na lista de peregrinos.
Mas nenhuma parte do app precisa do número: o certificado mostra o nome, a
conta já tem um celular ou e-mail conferido pelo código, e numa emergência a
equipe usa o nome, o celular e o contato de emergência. A LGPD pede o mínimo
necessário ([decisão 0016](0016-dados-pessoais-lgpd.md)).

## Decisão

- O cadastro pede só nome completo, contato de emergência (nome e celular) e
  o modo (a pé ou de bike). Não pede CPF, RG nem passaporte.
- A API não tem campo de documento, e o painel não mostra nem busca por
  documento.
- Se a associação ou as regras do certificado exigirem um documento, ele
  entra por uma decisão nova que substitui esta e diz para quê, quem vê e
  por quanto tempo fica.

## Consequências

- Sai o campo "CPF ou passaporte" da tela de cadastro, e no painel a linha
  "Documento" da Ocorrência e a busca por documento, quando essas telas
  ligarem na API.
- Um CPF vazado não pode sair da Rota da Luz, e o estrangeiro não precisa
  escolher entre CPF e passaporte.
- Duas pessoas com o mesmo nome só se distinguem pelo celular ou e-mail da
  conta.

## Como conferir

- Campo de CPF, RG ou passaporte no app, na API (tabela, JSON) ou no painel,
  sem uma decisão nova, contraria esta decisão.
