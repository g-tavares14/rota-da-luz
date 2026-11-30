# Cadastro do peregrino

Especificação do comportamento antes da implementação. Continua a
[sessão](../sessao/README.md): lá a conta nasce na confirmação do código, com
`profile_complete = false`; aqui fica o que o peregrino preenche para ela
ficar completa. Os diagramas UML estão em [diagramas.md](diagramas.md).

**Estado:** implementada na API (F1.5): as regras dos campos (seção 1), o CPF
cifrado (2.2), o banco (6), `PUT /v1/me/profile` e o perfil no `GET /v1/me`
(7), a `CPF_KEY` (8) e a limpeza das contas sem uso (5). No app (F1.10), a
tela de cadastro (`app/lib/telas/entrada/tela_cadastro.dart`) confere os
campos com as regras da seção 7, salva com `PUT /v1/me/profile` e guarda a
cópia no celular (4.1, 4.2 e 4.4); o campo virou só CPF (2.1). Falta editar
pelo Perfil (4.3).

**Nomes:** rotas, campos do JSON, valores, tabelas e variáveis de ambiente
aparecem já em inglês, como ficam na `api/` (regra do `CLAUDE.md`). O texto e
as mensagens de tela ficam em português.

## Resumo das decisões

| Assunto                 | Decisão                                                                                              |
| ----------------------- | ---------------------------------------------------------------------------------------------------- |
| O que o cadastro pede   | nome completo, CPF, contato de emergência (nome e celular) e se vai a pé ou de bike                  |
| CPF                     | obrigatório, com dígito conferido; sem passaporte ([decisão 0021](../decisoes/0021-cpf-so-entra.md)) |
| Como o CPF fica         | cifrado no banco (AES-256-GCM, `CPF_KEY`); a API só devolve uma parte, ao dono e ao painel           |
| Contato de emergência   | celular do Brasil, de outra pessoa; só usado no SOS                                                  |
| Quando a conta completa | no primeiro `PUT /v1/me/profile` válido; `profile_complete` não volta a `false`                      |
| Sem internet            | salvar pede internet; a tela guarda o que foi digitado e tenta de novo                               |
| Cópia no celular        | o app guarda o perfil para mostrar sem internet e para o SOS; "Sair deste celular" apaga             |
| Prazo (LGPD)            | o perfil vive com a conta; conta sem uso por 2 anos é apagada com ele                                |
| Ficha de saúde          | fica fora: é dado sensível e entra com a especificação do SOS                                        |

## 1. O que o cadastro guarda

Uma tela só ("Seus dados"), logo depois do código. Todos os campos são
obrigatórios.

| Campo            | JSON                      | Regra                                                                                    | Para quê                                                    |
| ---------------- | ------------------------- | ---------------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Nome completo    | `full_name`               | 2 palavras ou mais, de 3 a 100 caracteres; letras, espaço, hífen, apóstrofo e ponto      | sai igual no certificado; a equipe vê no painel             |
| CPF              | `cpf`                     | 11 números com os dígitos verificadores certos                                           | confirmar quem é a pessoa quando o nome não basta (seção 2) |
| Contato: nome    | `emergency_contact.name`  | de 2 a 60 caracteres, sem números ("Marcos (irmão)")                                     | quem a equipe procura numa emergência                       |
| Contato: celular | `emergency_contact.phone` | celular do Brasil, como no login (seção 2 da verificação); diferente do celular da conta | avisar e ligar numa emergência                              |
| Modo             | `travel_mode`             | `walk` (a pé) ou `bike` (de bike)                                                        | etapas, ritmo e regras do certificado                       |

- O nome fica como a pessoa digitou, só sem espaços nas pontas e com espaços
  repetidos trocados por um. Letras de qualquer alfabeto, com acento, valem.
  A API não muda maiúsculas: "Ana Paula de Souza" sai assim no certificado.
- Cada uma das 2 palavras do nome precisa de uma letra: em "Ana -", o hífen
  não é sobrenome. O apóstrofo curvo (`’`), que o teclado do iPhone escreve
  sozinho, vale como o reto. Se o nome tem um símbolo e também uma palavra só,
  a mensagem é a do símbolo.
- O nome do contato recusa também caracteres invisíveis (de controle), com a
  mesma mensagem dos números.
- O CPF é guardado só com os 11 números (`52998224725`), com ou sem pontos,
  hífen e espaços na entrada. Qualquer outro caractere, como uma letra, dá "O
  CPF tem 11 números."
- O celular vai para E.164 (`+5512998765432`), como o do login.
- A API confere tudo de novo. O app confere antes, com as mesmas regras e
  mensagens (seção 7), para a pessoa não esperar a rede para ver um erro.

## 2. CPF

O cadastro **pede o CPF**, obrigatório
([decisão 0021](../decisoes/0021-cpf-so-entra.md), que substituiu a
[0019](../decisoes/0019-cpf-no-cadastro.md)). Não aceita passaporte
nem outro documento.

- **Para quê:** confirmar quem é a pessoa quando o nome não basta. Na
  Ocorrência de um SOS, a equipe confere a identidade com bombeiros e SAMU; na
  revisão de um certificado, separa duas pessoas com o mesmo nome. Se a
  associação usar o CPF para mais alguma coisa, essa finalidade entra aqui
  antes.
- **Regra:** 11 números, com os dois dígitos verificadores conferidos pela
  conta da Receita Federal (módulo 11). Os 11 números iguais
  (`000.000.000-00`, `111.111.111-11`...) passam na conta, mas não existem, e
  são recusados.
- **Quem não tem CPF não completa o cadastro.** Estrangeiro pode tirar um CPF
  pela Receita Federal; se a associação receber muitos peregrinos de fora, uma
  decisão nova traz o passaporte de volta.
- **Não é único entre contas.** A mesma pessoa pode ter a conta do celular e a
  do e-mail (seção 2 da sessão), e uma trava deixaria alguém bloquear o CPF de
  outra pessoa cadastrando-o antes.
- **Não sai no certificado.** Se as regras do certificado pedirem, a
  especificação dele (F7.1) muda isso.

### 2.1 Na tela

O campo se chama "CPF", com teclado numérico e a máscara `000.000.000-00`.

**Mudança no que já existe:** a tela de hoje tem o campo "CPF ou
passaporte", que aceita letras. Na F1.10 ele vira só CPF.

### 2.2 Como o CPF fica guardado

- **Cifrado no banco**, com AES-256-GCM (`crypto/aes` e `crypto/cipher`, da
  biblioteca padrão do Go). A chave vem de `CPF_KEY`. Cada gravação sorteia
  um nonce de 12 bytes, e o id da conta entra como dado associado: o texto
  cifrado de uma conta não abre se for copiado para outra linha.
- O primeiro byte do texto cifrado diz a versão da chave, para dar para trocar
  de chave depois sem perder o que já está guardado.
- **Ao lado, a forma mascarada**, que é a única que sai da API, para o
  painel e para o próprio peregrino: `•••.982.247-••`, os seis números do
  meio, como no desenho do painel e como o governo publica CPF.
- Por que cifrar se o banco já é protegido: uma cópia de backup, um dump para
  depurar ou um acesso indevido ao banco não mostram o CPF em texto. O custo é
  uma chave a mais para guardar e nunca perder.
- **O CPF inteiro não sai da API**, nem para o dono da conta
  ([decisão 0021](../decisoes/0021-cpf-so-entra.md)): um token roubado não
  entrega o número. A API só abre o texto cifrado se uma decisão nova pedir.
- Ninguém da equipe vê o número inteiro nesta versão. Se a associação
  precisar (passar o CPF a bombeiros, por exemplo), entra por uma decisão
  nova, com registro de quem viu.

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
- Contato com celular de fora do Brasil fica fora deste escopo (seção 10).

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
preenchido com a cópia do celular, menos o CPF: o celular só tem a forma
mascarada, e o campo vem vazio, com ela como dica. Salvar usa o mesmo `PUT`
e as mesmas regras; `200` volta ao Perfil. Editar também pede internet
nesta versão.

### 4.4 Cópia no celular

- O app guarda o perfil que a API devolveu, para mostrar o Perfil e o
  certificado sem internet e para o SOS ter o contato.
- O perfil fica no banco local do app (F3.1). O celular guarda só o **CPF
  mascarado**; o inteiro não volta da API. Nada disso vai para o log. No
  Android, o `allowBackup="false"` (decisão 0016) e as regras de extração
  (`data_extraction_rules.xml`, Android 12 ou mais novo) deixam tudo fora do
  backup e da troca de aparelho.
- No Android, a tela do cadastro, que mostra o CPF digitado, bloqueia a
  captura de tela e a miniatura nos apps recentes (`TelaProtegida`).
- **"Sair deste celular" apaga a cópia** junto com os tokens.
- Quando a API diz que a sessão acabou (`401` na renovação), a cópia fica,
  como a fila de envio: o SOS continua com o contato. Se outra conta entrar
  neste celular, a cópia da anterior é apagada.

Decisão tomada na implementação: enquanto o banco local (F3.1) não existe,
a cópia inteira fica no `flutter_secure_storage`, numa chave própria, ao
lado dos tokens. Quando a F3.1 chegar, ela passa para o banco local.

## 5. Dados pessoais (LGPD)

- **Quem decide sobre os dados** (controladora) é a associação. A Política de
  privacidade, que a tela Entrar já cita ("Ao continuar, você aceita..."), é
  texto dela e ainda precisa ser escrita.
- **Para quê**: cada campo tem uma finalidade só, a da tabela da seção 1. O
  contato de emergência não serve para propaganda nem pesquisa, e o CPF
  não serve para cruzar com outras bases.
- **Base legal proposta** (a confirmar com a associação): o nome, o CPF,
  o modo e o celular da conta, para prestar o serviço que o
  peregrino pede (art. 7º, V); o contato de emergência, para proteger a vida
  do peregrino (art. 7º, VII).
- **Quem vê**:
  - o próprio peregrino, no Perfil, com o CPF mascarado; para editar,
    digita o CPF de novo;
  - a equipe do painel vê o nome e o modo nas listas, e o CPF só mascarado;
    o contato de emergência, só na tela da Ocorrência de um SOS
    (especificações do painel e do SOS). A busca por CPF na lista de
    peregrinos procura só nos números que a máscara mostra;
  - a exportação da lista de peregrinos não leva CPF, celular nem
    contato (como já faz `painel/src/telas/peregrinos/exportar.ts`).
- **Log**: nunca o nome, o CPF (nem mascarado), o nome do contato ou um
  celular. Só o id da conta.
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
  `full_name`, `cpf_encrypted` (`bytea`), `cpf_masked`, `emergency_name`,
  `emergency_phone`, `travel_mode` (`CHECK IN ('walk', 'bike')`),
  `created_at`, `updated_at`. Os tamanhos e o formato E.164 também viram
  `CHECK`, como nas outras tabelas.
- `accounts` ganha `last_seen_at`, gravado na confirmação do código e na
  renovação (as escritas que já existem), para o prazo de 2 anos. As contas
  que já existiam contam como usadas no dia da migração.
- A renovação não espera se a conta estiver travada, e aí não grava o
  `last_seen_at`. A confirmação trava a conta e depois as sessões dela, e a
  renovação faz o contrário: se esperasse, as duas poderiam travar uma à
  outra. Perder uma renovação não faz diferença num prazo de 2 anos.
- O `PUT` grava numa transação só: `INSERT ... ON CONFLICT (account_id) DO
UPDATE` no perfil e `profile_complete = true` na conta. O CPF é
  cifrado antes, na camada do cadastro; o banco nunca recebe o número em
  texto.

## 7. API

### `PUT /v1/me/profile`

Rota protegida do app (`Authorization: Bearer rdl_at_...`), só com
`Content-Type: application/json`. Troca o perfil inteiro: o primeiro
cadastro e a edição são o mesmo pedido, e repetir dá no mesmo.

```json
{
  "full_name": "Ana Paula Ribeiro",
  "cpf": "529.982.247-25",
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
    "cpf_masked": "•••.982.247-••",
    "emergency_contact": {
      "name": "Marcos (irmão)",
      "phone": "+5512998765432"
    },
    "travel_mode": "walk",
    "updated_at": "2027-03-10T09:05:00Z"
  }
}
```

Nenhuma resposta traz o CPF inteiro, nem para o dono da conta: só
`cpf_masked` ([decisão 0021](../decisoes/0021-cpf-so-entra.md)).

Campo inválido ou faltando: `422`, com uma mensagem por campo, que o app
mostra embaixo de cada um:

```json
{
  "error": "invalid_profile",
  "message": "Confira os campos marcados.",
  "fields": {
    "full_name": "Escreva o nome completo, como vai sair no certificado.",
    "cpf": "Esse CPF não existe. Confira os números.",
    "emergency_contact.phone": "Use o celular de outra pessoa, não o seu."
  }
}
```

| Campo                     | Quando                             | Mensagem                                                   |
| ------------------------- | ---------------------------------- | ---------------------------------------------------------- |
| `full_name`               | vazio ou uma palavra só            | Escreva o nome completo, como vai sair no certificado.     |
| `full_name`               | número, símbolo ou mais de 100     | Use só letras no nome, até 100.                            |
| `cpf`                     | vazio                              | Digite o seu CPF.                                          |
| `cpf`                     | sem 11 números                     | O CPF tem 11 números.                                      |
| `cpf`                     | dígito errado ou 11 números iguais | Esse CPF não existe. Confira os números.                   |
| `emergency_contact.name`  | vazio                              | Diga quem avisar numa emergência.                          |
| `emergency_contact.name`  | número, ou fora de 2 a 60          | Escreva o nome e o parentesco, sem números, até 60 letras. |
| `emergency_contact.phone` | vazio                              | Digite o celular do contato com o DDD.                     |
| `emergency_contact.phone` | não é celular do Brasil            | Confira o número: o DDD e mais 9 números, começando com 9. |
| `emergency_contact.phone` | DDD que não existe                 | Esse DDD não existe. Confira os 2 primeiros números.       |
| `emergency_contact.phone` | igual ao celular da conta          | Use o celular de outra pessoa, não o seu.                  |
| `travel_mode`             | vazio ou outro valor               | Escolha se vai a pé ou de bike.                            |

Os outros erros são os de sempre: `400 invalid_request` (JSON quebrado),
`415 unsupported_media_type` e o `401 unauthorized` das rotas protegidas.

### `GET /v1/me`

Ganha `profile` ao lado de `account`, no formato acima, ou `null` enquanto a
conta não tem perfil. Se o perfil existe e não dá para ler (banco fora), a
resposta é `500 internal_error`, e não `null`: o app não pode pedir de novo um cadastro que já foi feito.

## 8. Configuração

| Variável  | MVP local                                                   | Produção                                                |
| --------- | ----------------------------------------------------------- | ------------------------------------------------------- |
| `CPF_KEY` | vazia: usa uma chave fixa de desenvolvimento e avisa no log | obrigatória: 32 bytes em base64; sem ela a API não sobe |

Diferente da `CODE_SECRET`, a chave não pode ser sorteada a cada vez que a
API sobe: os CPFs gravados com a chave anterior não abririam mais. Em
produção, ela fica no cofre de segredos do servidor, com cópia de segurança
fora dele.

## 9. Testes que a implementação precisa ter

- Cada regra da tabela da seção 7, com a mensagem certa no campo certo, e
  vários campos errados no mesmo pedido.
- CPF: um válido passa com e sem pontuação, um com o último dígito trocado é
  recusado, e os 11 iguais são recusados.
- Um CPF com letras, como o passaporte da tela antiga, é recusado.
- O CPF cifrado abre com a chave e o id da conta certos, e não abre com
  o id de outra conta. A coluna nunca tem o número em texto.
- A máscara sai no formato da seção 2.2, e nenhuma resposta traz o CPF
  inteiro.
- Primeiro `PUT` liga `profile_complete`; o segundo troca o perfil e mantém
  `true`.
- Contato igual ao celular da conta é recusado; conta de e-mail aceita
  qualquer celular válido.
- Nome com acento, apóstrofo e hífen passa; espaços repetidos viram um.
- Nenhum nome, CPF ou celular no log.
- Em produção, a API não sobe sem a `CPF_KEY`.
- Apagar a conta apaga o perfil; a limpeza apaga a conta sem uso há 2 anos e
  deixa a de 1 ano e 11 meses.

## 10. Fora deste escopo

- **Ficha de saúde** (sangue, alergias, remédios, "Saúde (opcional)" no
  Perfil): é dado pessoal sensível (art. 11 da LGPD), pede consentimento
  próprio e só serve no SOS. Entra com a especificação do SOS.
- **Apagar a conta pelo app**: a LGPD garante o pedido (art. 18). Até existir
  o botão, o pedido vai pelo contato da associação.
- Mostrar o CPF inteiro para a equipe do painel.
- Passaporte ou outro documento para quem não tem CPF.
- Trocar a `CPF_KEY` e cifrar de novo o que já está guardado (o byte de
  versão deixa o caminho pronto).
- Contato de emergência com celular de fora do Brasil, e mais de um contato.
- Editar o perfil sem internet (vai pela fila de saída, F3.8, se fizer falta).
- Juntar a conta do celular e a do e-mail (seção 2 da sessão).
