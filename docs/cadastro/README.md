# Cadastro do peregrino

Especificação do comportamento antes da implementação. Continua a
[sessão](../sessao/README.md): lá a conta nasce na confirmação do código, com
`profile_complete = false`; aqui fica o que o peregrino preenche para ela
ficar completa. Os diagramas UML estão em [diagramas.md](diagramas.md).

**Estado:** especificação. A tela já existe só visual
(`app/lib/telas/entrada/tela_cadastro.dart`, passo 1 de 3). A API entra na
F1.5 (`PUT /v1/me/profile`) e o app passa a salvar na F1.10.

**Nomes:** rotas, campos do JSON, valores e tabelas aparecem já em inglês,
como ficam na `api/` (regra do `CLAUDE.md`). O texto e as mensagens de tela
ficam em português.

## Resumo das decisões

| Assunto                 | Decisão                                                                                  |
| ----------------------- | ---------------------------------------------------------------------------------------- |
| O que o cadastro pede   | nome completo, contato de emergência (nome e celular) e se vai a pé ou de bike           |
| Documento (CPF)         | não pede ([decisão 0019](../decisoes/0019-cadastro-sem-documento.md))                    |
| Contato de emergência   | celular do Brasil, de outra pessoa; só usado no SOS                                      |
| Quando a conta completa | no primeiro `PUT /v1/me/profile` válido; `profile_complete` não volta a `false`          |
| Sem internet            | salvar pede internet; a tela guarda o que foi digitado e tenta de novo                   |
| Cópia no celular        | o app guarda o perfil para mostrar sem internet e para o SOS; "Sair deste celular" apaga |
| Prazo (LGPD)            | o perfil vive com a conta; conta sem uso por 2 anos é apagada com ele                    |
| Ficha de saúde          | fica fora: é dado sensível e entra com a especificação do SOS                            |

## 1. O que o cadastro guarda

Uma tela só ("Seus dados"), logo depois do código. Todos os campos são
obrigatórios.

| Campo            | JSON                      | Regra                                                                                    | Para quê                                        |
| ---------------- | ------------------------- | ---------------------------------------------------------------------------------------- | ----------------------------------------------- |
| Nome completo    | `full_name`               | 2 palavras ou mais, de 3 a 100 caracteres; letras, espaço, hífen, apóstrofo e ponto      | sai igual no certificado; a equipe vê no painel |
| Contato: nome    | `emergency_contact.name`  | de 2 a 60 caracteres, sem números ("Marcos (irmão)")                                     | quem a equipe procura numa emergência           |
| Contato: celular | `emergency_contact.phone` | celular do Brasil, como no login (seção 2 da verificação); diferente do celular da conta | avisar e ligar numa emergência                  |
| Modo             | `travel_mode`             | `walk` (a pé) ou `bike` (de bike)                                                        | etapas, ritmo e regras do certificado           |

- O nome fica como a pessoa digitou, só sem espaços nas pontas e com espaços
  repetidos trocados por um. Letras de qualquer alfabeto, com acento, valem.
  A API não muda maiúsculas: "Ana Paula de Souza" sai assim no certificado.
- O celular vai para E.164 (`+5512998765432`), como o do login.
- A API confere tudo de novo. O app confere antes, com as mesmas regras e
  mensagens (seção 7), para a pessoa não esperar a rede para ver um erro.

## 2. Documento

O cadastro **não pede CPF nem passaporte**
([decisão 0019](../decisoes/0019-cadastro-sem-documento.md)).

- Nada no app usa o documento: o certificado mostra o nome, a conta já tem um
  celular ou e-mail conferido pelo código, e numa emergência a equipe usa o
  nome, o celular e o contato.
- A LGPD pede o mínimo necessário (decisão 0016). CPF vazado vira golpe; um
  dado que não existe não vaza.
- Estrangeiro não precisa escolher entre CPF e passaporte.

Se a associação ou as regras do certificado exigirem um documento, ele entra
por uma decisão nova, que diz para quê, quem vê e por quanto tempo fica.

**Mudança no que já existe:** sai o campo "CPF ou passaporte" da tela de
cadastro (F1.10). No painel, a linha "Documento" da Ocorrência e a busca por
documento na lista de peregrinos saem quando essas telas ligarem na API.

## 3. Contato de emergência

- Precisa ser **celular**: se o peregrino acionar o SOS, o contato é avisado
  por SMS (como no desenho do painel, "Recebeu o SMS às 14:39"). Como o aviso
  sai é assunto da especificação do SOS.
- Precisa ser **outra pessoa**: se a conta nasceu do celular, o contato não
  pode ter o mesmo número. Conta que nasceu do e-mail não tem com o que
  comparar.
- Um contato só. Mais de um fica para depois, se a associação pedir.
- A tela avisa embaixo do campo: "Só usamos este número se você acionar o
  SOS. Avise essa pessoa de que ela é o seu contato." É o dado de outra
  pessoa, e ela não usa o app.
- Contato com celular de fora do Brasil fica fora deste escopo (seção 9).

## 4. No app

### 4.1 Conta nova

1. A confirmação do código responde com `profile_complete: false`: o app
   abre o Cadastro, passo 1.
2. "Continuar" confere os campos na tela. Se algum está errado, marca e não
   envia.
3. Envia `PUT /v1/me/profile`. `200`: guarda a cópia do perfil (4.4) e vai
   para o passo 2 (Permissões).
4. `422 invalid_profile`: marca os campos com as mensagens da API.
5. Sem resposta, tempo esgotado ou `5xx`: fica na tela com tudo o que foi
   digitado e mostra "Sem internet agora. Seus dados continuam aqui; toque em
   Continuar de novo."
6. `401`: o cliente HTTP renova a sessão e repete, como em qualquer rota
   (seção 3.4 da sessão).

Salvar pede internet: o contato de emergência precisa estar na API antes da
caminhada, porque é a equipe que o procura numa emergência. O cadastro
acontece logo depois do código, que já pediu internet, então isso quase
nunca pesa.

Se o app fechar antes de salvar, a conta continua incompleta e o próximo
`GET /v1/me` leva de novo ao Cadastro, com os campos vazios.

### 4.2 Conta antiga

Com `profile_complete: true`, o app pula o passo 1. Os passos 2 e 3
(permissões e pacote offline) são do celular, não da conta; quando um celular
novo passa por eles é assunto das especificações deles (fase 3).

### 4.3 Editar

"Editar" e "Contato de emergência", no Perfil, abrem o mesmo formulário,
preenchido com a cópia do celular. Salvar usa o mesmo `PUT` e as mesmas
regras; `200` volta ao Perfil. Editar também pede internet nesta versão.

### 4.4 Cópia no celular

- O app guarda o perfil que a API devolveu, para mostrar o Perfil e o
  certificado sem internet e para o SOS ter o contato.
- Fica no banco local do app (F3.1), nunca no log. No Android, o
  `allowBackup="false"` (decisão 0016) já deixa a cópia fora do backup.
- **"Sair deste celular" apaga a cópia** junto com os tokens.
- Quando a API diz que a sessão acabou (`401` na renovação), a cópia fica,
  como a fila de envio: o SOS continua com o contato. Se outra conta entrar
  neste celular, a cópia da anterior é apagada.

## 5. Dados pessoais (LGPD)

- **Quem decide sobre os dados** (controladora) é a associação. A Política de
  privacidade, que a tela Entrar já cita ("Ao continuar, você aceita..."), é
  texto dela e ainda precisa ser escrita.
- **Para quê**: cada campo tem uma finalidade só, a da tabela da seção 1. O
  contato de emergência não serve para propaganda nem pesquisa.
- **Base legal proposta** (a confirmar com a associação): o nome, o modo e o
  celular da conta, para prestar o serviço que o peregrino pede (art. 7º, V);
  o contato de emergência, para proteger a vida do peregrino (art. 7º, VII).
- **Quem vê**:
  - o próprio peregrino, no Perfil;
  - a equipe do painel vê o nome e o modo nas listas; o contato de emergência
    só na tela da Ocorrência de um SOS (especificações do painel e do SOS);
  - a exportação da lista de peregrinos não leva celular nem contato (como já
    faz `painel/src/telas/peregrinos/exportar.ts`).
- **Log**: nunca o nome, o nome do contato ou um celular. Só o id da conta.
- **Histórico**: não há. Cada `PUT` troca o perfil inteiro, e o anterior
  some.
- **Prazo**: o perfil vive com a conta. Apagar a conta apaga o perfil e as
  sessões dela na mesma transação (`ON DELETE CASCADE`). Uma conta sem uso
  por **2 anos** (nenhum código confirmado e nenhuma renovação) é apagada pela
  tarefa de limpeza que já roda de hora em hora. Dois anos cobrem quem faz a
  rota uma vez por ano. Quanto tempo o certificado precisa ser conferível, e
  o que sobra dele quando a conta é apagada, decide a especificação do
  certificado (F7.1); se ela pedir mais, este prazo muda junto.

## 6. Banco

- `profiles`: `account_id` (chave, `REFERENCES accounts ON DELETE CASCADE`),
  `full_name`, `emergency_name`, `emergency_phone`, `travel_mode`
  (`CHECK IN ('walk', 'bike')`), `created_at`, `updated_at`. Os tamanhos e o
  formato E.164 também viram `CHECK`, como nas outras tabelas.
- `accounts` ganha `last_seen_at`, gravado na confirmação do código e na
  renovação (as escritas que já existem), para o prazo de 2 anos.
- O `PUT` grava numa transação só: `INSERT ... ON CONFLICT (account_id) DO
UPDATE` no perfil e `profile_complete = true` na conta.

## 7. API

### `PUT /v1/me/profile`

Rota protegida do app (`Authorization: Bearer rdl_at_...`), só com
`Content-Type: application/json`. Troca o perfil inteiro: o primeiro
cadastro e a edição são o mesmo pedido, e repetir dá no mesmo.

```json
{
  "full_name": "Ana Paula Ribeiro",
  "emergency_contact": { "name": "Marcos (irmão)", "phone": "(12) 99876-5432" },
  "travel_mode": "walk"
}
```

`200`, com `Cache-Control: no-store`, no mesmo formato do `GET /v1/me`:

```json
{
  "account": {
    "id": "5f1c...",
    "phone": "+5512991234567",
    "email": null,
    "profile_complete": true
  },
  "profile": {
    "full_name": "Ana Paula Ribeiro",
    "emergency_contact": {
      "name": "Marcos (irmão)",
      "phone": "+5512998765432"
    },
    "travel_mode": "walk",
    "updated_at": "2027-03-10T09:05:00Z"
  }
}
```

Campo inválido ou faltando: `422`, com uma mensagem por campo, que o app
mostra embaixo de cada um:

```json
{
  "error": "invalid_profile",
  "message": "Confira os campos marcados.",
  "fields": {
    "full_name": "Escreva o nome completo, como vai sair no certificado.",
    "emergency_contact.phone": "Use o celular de outra pessoa, não o seu."
  }
}
```

| Campo                     | Quando                         | Mensagem                                                   |
| ------------------------- | ------------------------------ | ---------------------------------------------------------- |
| `full_name`               | vazio ou uma palavra só        | Escreva o nome completo, como vai sair no certificado.     |
| `full_name`               | número, símbolo ou mais de 100 | Use só letras no nome, até 100.                            |
| `emergency_contact.name`  | vazio                          | Diga quem avisar numa emergência.                          |
| `emergency_contact.name`  | número, ou fora de 2 a 60      | Escreva o nome e o parentesco, sem números, até 60 letras. |
| `emergency_contact.phone` | vazio                          | Digite o celular do contato com o DDD.                     |
| `emergency_contact.phone` | não é celular do Brasil        | Confira o número: o DDD e mais 9 números, começando com 9. |
| `emergency_contact.phone` | DDD que não existe             | Esse DDD não existe. Confira os 2 primeiros números.       |
| `emergency_contact.phone` | igual ao celular da conta      | Use o celular de outra pessoa, não o seu.                  |
| `travel_mode`             | vazio ou outro valor           | Escolha se vai a pé ou de bike.                            |

Os outros erros são os de sempre: `400 invalid_request` (JSON quebrado),
`415 unsupported_media_type` e o `401 unauthorized` das rotas protegidas.

### `GET /v1/me`

Ganha `profile` ao lado de `account`, no formato acima, ou `null` enquanto a
conta não tem perfil.

## 8. Testes que a implementação precisa ter

- Cada regra da tabela da seção 7, com a mensagem certa no campo certo, e
  vários campos errados no mesmo pedido.
- Primeiro `PUT` liga `profile_complete`; o segundo troca o perfil e mantém
  `true`.
- Contato igual ao celular da conta é recusado; conta de e-mail aceita
  qualquer celular válido.
- Nome com acento, apóstrofo e hífen passa; espaços repetidos viram um.
- Nenhum nome ou celular no log.
- Apagar a conta apaga o perfil; a limpeza apaga a conta sem uso há 2 anos e
  deixa a de 1 ano e 11 meses.

## 9. Fora deste escopo

- **Ficha de saúde** (sangue, alergias, remédios, "Saúde (opcional)" no
  Perfil): é dado pessoal sensível (art. 11 da LGPD), pede consentimento
  próprio e só serve no SOS. Entra com a especificação do SOS.
- **Apagar a conta pelo app**: a LGPD garante o pedido (art. 18). Até existir
  o botão, o pedido vai pelo contato da associação.
- Contato de emergência com celular de fora do Brasil, e mais de um contato.
- Editar o perfil sem internet (vai pela fila de saída, F3.8, se fizer falta).
- Juntar a conta do celular e a do e-mail (seção 2 da sessão).
