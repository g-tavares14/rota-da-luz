# Verificação por código (SMS e e-mail)

Especificação do comportamento antes da implementação. Os diagramas UML
estão em [diagramas.md](diagramas.md).

**Estado:** o pedido e a confirmação do código (seções 2 a 4) estão
implementados na API (`api/internal/verification`), e a confirmação certa já
abre a sessão do app ([docs/sessao](../sessao/README.md)). No app, a tela
"Entrar" (`app/lib/telas/entrada/tela_entrar.dart`) já pede o código em
`POST /v1/verifications`, mostra os erros da API e abre "Digite o código" com
o destino mascarado e o relógio de reenvio. Lá, "Reenviar código" pede outro
código na API. Quem volta para Entrar e pede de novo para o mesmo destino
antes de 60 s cai de novo em "Digite o código", com o código já enviado.
"Confirmar" chama `POST /v1/verifications/{id}/confirmation`, mostra os erros
da API no campo e, com o código certo, abre a sessão
([docs/sessao](../sessao/README.md)); depois de um reenvio, a tela confere o
código novo.

**Nomes na API:** este documento foi escrito com nomes em português, mas na
`api/` rotas, campos do JSON, valores e variáveis de ambiente ficam em inglês
(regra do `CLAUDE.md`). A correspondência:

| Aqui                                       | Na API                                                          |
| ------------------------------------------ | --------------------------------------------------------------- |
| `POST /v1/verificacoes`                    | `POST /v1/verifications`                                        |
| `canal`, `destino`, `finalidade`           | `channel`, `destination`, `purpose`                             |
| `entrar_app`, `entrar_painel`              | `app_login`, `panel_login`                                      |
| `destino_mascarado`, `expira_em`           | `masked_destination`, `expires_at`                              |
| `reenviar_em`, `tentar_de_novo_em`         | `resend_at`, `retry_at`                                         |
| `erro`, `mensagem`                         | `error`, `message` (a mensagem continua em português)           |
| `celular_invalido`, `ddd_invalido`         | `invalid_phone`, `invalid_area_code`                            |
| `email_invalido`                           | `invalid_email`                                                 |
| `aguarde_reenvio`, `limite_de_envios`      | `resend_too_soon`, `too_many_codes`                             |
| `falha_no_envio`                           | `send_failed`                                                   |
| `POST /v1/verificacoes/{id}/confirmacao`   | `POST /v1/verifications/{id}/confirmation`                      |
| `codigo`, `tentativas_restantes`           | `code`, `attempts_remaining`                                    |
| `codigo_incorreto`                         | `wrong_code` (e `invalid_code` sem 6 números)                   |
| `codigo_expirado`, `codigo_bloqueado`      | `code_expired`, `code_blocked`                                  |
| `codigo_substituido`, `codigo_usado`       | `code_replaced`, `code_used`                                    |
| `verificacao_nao_encontrada`               | `verification_not_found`                                        |
| `cadastro_completo`                        | `profile_complete`                                              |
| estados `enviando`, `enviada`, `falhou`... | `sending`, `sent`, `failed`, `confirmed`, `blocked`, `replaced` |
| `SMS_PROVEDOR`, `AMBIENTE=producao`        | `SMS_PROVIDER`, `APP_ENV=production`                            |
| `SMTP_PORTA`, `SMTP_USUARIO`, `SMTP_SENHA` | `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`                   |
| `EMAIL_REMETENTE`, `CODIGO_CHAVE`          | `EMAIL_FROM`, `CODE_SECRET`                                     |

Decisões tomadas na implementação:

- O SMS falso também vai para o Mailpit (`SMS_PROVIDER=mailpit`, o padrão no
  computador); `console` deixa só no log.
- A espera de 60 s conta a partir do último código que **não falhou**: depois
  de uma falha de envio a pessoa pode tentar de novo na hora (o pedido que
  falhou ainda conta no limite por hora e por dia).
- Os limites são conferidos numa transação com trava por destino e por IP,
  assim pedidos ao mesmo tempo não passam juntos do limite.
- A limpeza (3.7) roda dentro da API a cada hora.
- O IP vem só da conexão; `X-Forwarded-For` não é usado até a API ficar atrás
  de um proxy conhecido. Em IPv6 o limite conta a rede /64 do cliente, porque
  trocar de endereço dentro dela é trivial.
- A rota só aceita `Content-Type: application/json` (senão, `415`). Assim uma
  página de outro site não consegue fazer o pedido do navegador dos visitantes
  sem o preflight de CORS, o que espalharia os pedidos por muitos IPs.
- O relógio dos limites é lido depois das travas (`clock_timestamp()`), não
  no começo da transação. Na confirmação, o mesmo: o prazo de 10 minutos é
  conferido com a hora lida depois do `FOR UPDATE`.
- Um código que não tem 6 números responde `422 invalid_code` sem gastar
  tentativa: não pode estar certo, e o app já confere isso antes.
- Código vencido também não gasta tentativa; a verificação continua `sent`.
- Verificação que ainda está `sending` ou que `failed` responde `404`: o
  código não chegou à pessoa.
- A confirmação termina a transação mesmo se o app desistir no meio do
  pedido, para uma tentativa errada não sumir com a conexão caída.
- Em `development`, sem `CODE_SECRET`, a API sorteia uma chave ao subir.

## Resumo das decisões

| Assunto             | Decisão                                                                                             |
| ------------------- | --------------------------------------------------------------------------------------------------- |
| Formato do código   | 6 números, gerados com `crypto/rand`                                                                |
| Validade            | 10 minutos a partir da criação, medidos pelo relógio do PostgreSQL                                  |
| Tentativas          | até 5 por código; na 5ª errada o código é bloqueado                                                 |
| Reenvio             | depois de 60 s (o mesmo relógio da tela); gera um código novo e anula o anterior                    |
| Limite de envios    | por destino e finalidade, 5 por hora e 10 por dia; por hora, 100 por IPv4, 20 por /64 e 100 por /48 |
| Erros               | 10 códigos errados em 24 h no destino e finalidade: sem código novo até os mais velhos saírem       |
| IP atrás de proxy   | `X-Forwarded-For` só da conexão que vem de um proxy de `TRUSTED_PROXIES`                            |
| Orçamento de SMS    | 200 SMS por hora e 1.000 por dia para a API inteira; esgotado, `503` e a sugestão do e-mail         |
| Armazenamento       | só o HMAC-SHA256 do código, com uma chave secreta do servidor; nunca o código em texto              |
| Celular             | só Brasil: `+55`, DDD da lista da Anatel, 9 números começando com 9; guardado em E.164              |
| E-mail              | `net/mail` mais regras próprias; guardado em minúsculas                                             |
| E-mail no MVP local | [Mailpit](https://mailpit.axllent.org) no Docker + [go-mail](https://github.com/wneessen/go-mail)   |
| SMS no MVP local    | enviador falso que escreve o SMS no log da API, atrás de uma interface pronta para Zenvia ou Twilio |

## 1. Fluxo

Entrar e criar conta são o mesmo fluxo e não têm senha (ver README do app):

1. Na tela **Entrar**, a pessoa digita o celular (ou o e-mail) e toca em
   "Receber código".
2. O app chama `POST /v1/verificacoes`. A API valida o destino, confere os
   limites, gera o código, guarda o hash e envia.
3. O app abre **Digite o código** com o destino mascarado que a API devolveu e
   o relógio de reenvio.
4. A pessoa digita os 6 números e toca em "Confirmar". O app chama
   `POST /v1/verificacoes/{id}/confirmacao`.
5. Se o código está certo, a API marca a verificação como usada, encontra ou
   cria a conta ligada àquele destino e devolve a sessão. O app vai para o
   **Cadastro** (conta nova ou incompleta) ou direto para o **Caminho**.

A sessão (tokens de acesso e de renovação) está na
[especificação da sessão](../sessao/README.md). Aqui basta saber que a
confirmação certa devolve uma sessão e o campo `cadastro_completo`
(`profile_complete` na API).

O painel da associação usa a mesma peça como segundo passo depois da senha
("Depois da senha, enviamos um código para o seu celular."). Para isso a
verificação tem um campo `finalidade`: `entrar_app` ou `entrar_painel`. A
verificação `entrar_painel` só nasce depois da senha certa, pelas rotas do
painel (seção 4.3 da [sessão](../sessao/README.md)).

## 2. Validação do destino

O app valida para dar a mensagem na hora, mas **quem decide é a API**: o app
pode estar desatualizado.

Antes de validar, a API normaliza o texto: tira espaços nas pontas, e no
celular tira tudo que não for número.

### 2.1 Celular brasileiro

Regras, nesta ordem:

1. Depois de tirar a pontuação, sobram **11 números** (`DDD + 9 números`) ou
   **13 números começando com `55`** (quem colou o número com `+55`). Com 13,
   tira o `55` da frente.
2. O **DDD** (os 2 primeiros) está na lista de DDDs válidos da Anatel, abaixo.
   `00`, `20`, `23`, `25`, `26`, `29`, `30`, `36`, `39`, `40`, `50`, `52`,
   `56`–`60`, `70`, `72`, `76`, `78`, `80` e `90` não existem.
3. O **3º número é `9`**: todo celular no Brasil tem 9 números e começa com 9.
   Telefone fixo não recebe SMS, então não serve aqui.
4. Guarda em **E.164**: `+55` + DDD + número, sem espaços. Exemplo:
   `(12) 99123-4567` vira `+5512991234567`.

DDDs válidos (67):

```
11 12 13 14 15 16 17 18 19
21 22 24 27 28
31 32 33 34 35 37 38
41 42 43 44 45 46 47 48 49
51 53 54 55
61 62 63 64 65 66 67 68 69
71 73 74 75 77 79
81 82 83 84 85 86 87 88 89
91 92 93 94 95 96 97 98 99
```

Exemplos:

| Digitado            | Resultado                                   |
| ------------------- | ------------------------------------------- |
| `(12) 99123-4567`   | `+5512991234567`                            |
| `+55 12 99123-4567` | `+5512991234567`                            |
| `12991234567`       | `+5512991234567`                            |
| `(12) 3123-4567`    | inválido: fixo, não recebe SMS              |
| `(20) 99123-4567`   | inválido: DDD 20 não existe                 |
| `(12) 89123-4567`   | inválido: celular começa com 9              |
| `+351 912 345 678`  | inválido: só números do Brasil por enquanto |

Na Go, a regra é uma função pequena com a tabela de DDDs, sem dependência. A
biblioteca [nyaruka/phonenumbers](https://github.com/nyaruka/phonenumbers)
(porta da libphonenumber do Google) só vale a pena quando o app aceitar
números de outros países.

O app confere os 11 números, o 9 e o DDD pela mesma tabela (`celularCompleto`
e `dddValido` em `app/lib/componentes/formatadores.dart`), para o erro aparecer
antes de gastar a internet do peregrino.

### 2.2 E-mail

1. Tira os espaços das pontas. Até **254 caracteres** no total e **64 antes do
   `@`**.
2. `net/mail.ParseAddress` aceita, **e** o endereço que ela devolve é igual ao
   texto digitado. Isso recusa formas como `Ana <ana@x.com>` que a função
   aceitaria.
3. Tem exatamente um `@`, e o domínio tem pelo menos um ponto, sem ponto no
   começo, no fim ou dois seguidos. A última parte do domínio tem 2 letras ou
   mais.
4. Guarda **tudo em minúsculas**. Na teoria a parte antes do `@` diferencia
   maiúsculas, mas nenhum provedor comum faz isso, e guardar duas contas para
   `Ana@` e `ana@` seria pior.

O MVP não confere se o domínio recebe e-mail (registro MX) nem bloqueia
e-mails temporários. O código chegar já prova que o e-mail existe.

### 2.3 Respostas de erro da validação

`422` com o motivo e uma mensagem pronta para a tela:

| `erro`             | Mensagem                                                   |
| ------------------ | ---------------------------------------------------------- |
| `celular_invalido` | Confira o número: o DDD e mais 9 números, começando com 9. |
| `ddd_invalido`     | Este DDD não existe. Confira os 2 primeiros números.       |
| `email_invalido`   | Confira o e-mail, ex.: nome@email.com                      |

A primeira e a terceira são as mesmas que o app já mostra.

## 3. O código

### 3.1 Geração

- 6 números, de `000000` a `999999`, com `crypto/rand` (`rand.Int` com
  `rand.Reader`). Nunca `math/rand`.
- Zeros à esquerda contam: `004512` é um código válido.

### 3.2 Validade de 10 minutos

- `expira_em = criado_em + 10 min`, calculado **no PostgreSQL** (`now()`),
  assim várias instâncias da API não discordam por causa do relógio.
- Depois de vencido, o código não vale mais, mesmo que esteja certo. A
  pessoa pede outro.
- A API devolve `expira_em` para o app, mas o app não precisa mostrar o tempo:
  a tela atual não mostra, e só o servidor decide.

### 3.3 Tentativas

- Até **5 tentativas** por código, contando a certa.
- Cada erro devolve quantas restam. Na 5ª errada o código fica **bloqueado**
  e só um código novo resolve.
- Conta: com 5 códigos por hora e 5 tentativas cada, quem tenta adivinhar tem
  25 chances em 1 milhão por hora (0,0025%).
- **Orçamento de erros:** com **10 códigos errados em 24 horas** no mesmo
  destino e finalidade, a API não manda código novo para ele (`429
too_many_codes`) até os erros mais velhos saírem da janela. Os erros contam
  pela hora em que o código foi pedido. Assim são cerca de 10 palpites por
  dia por conta, e não 50 ([decisão 0023](../decisoes/0023-limites-dos-codigos.md)).

### 3.4 Reenvio

- O botão "Reenviar código" aparece depois de **60 s**, como a tela já faz
  (`ReenvioDeCodigo`, `espera: 60 s`). A API confere o mesmo intervalo e
  devolve `reenviar_em` para o app acertar o relógio.
- Reenviar é chamar `POST /v1/verificacoes` de novo com o mesmo destino. A API
  cria uma verificação nova com **código novo** e, quando o envio dá certo,
  marca a anterior como **substituída** (se o envio falha, o código anterior
  continua valendo). Só o código mais recente vale; mandar o mesmo código de
  novo não ajuda, porque quem não recebeu o primeiro também não sabe qual era.
- Limites por destino e finalidade: **5 códigos por hora e 10 por dia**. A
  espera de 60 s também é por finalidade: um código do painel não segura o do
  app.
- Limites por IP, por hora (protegem a conta de SMS de quem tenta mandar para
  vários números): **100 por IPv4**, porque um endereço pode ser de milhares
  de celulares no CGNAT; **20 por rede /64 do IPv6**, que é de um cliente só;
  e **100 por rede /48 do IPv6**, para quem tem um bloco inteiro não trocar
  de /64 a cada pedido.
- Passou do limite: `429` com quando dá para tentar de novo.
- A transação trava só o destino. Pedidos simultâneos do mesmo IP podem
  passar juntos do limite por IP, no máximo pelo número de pedidos ao mesmo
  tempo; o limite por destino continua exato.
- **IP atrás de proxy:** `TRUSTED_PROXIES` lista os endereços e redes dos
  proxies da frente, separados por vírgula (`10.0.0.0/8,192.0.2.10`). Só
  quando a conexão vem de um deles, a API lê o `X-Forwarded-For` da direita
  para a esquerda e usa o primeiro endereço que não é de proxy. Sem a
  variável, vale o endereço da conexão. O cabeçalho de quem não é proxy
  nunca é lido, senão qualquer um inventaria o IP e fugiria do limite.
- No e-mail, o "+sufixo" antes do @ não conta como outro destino para os
  limites e para a espera de 60 s: `ana+1@email.com` e `ana+2@email.com`
  chegam na mesma caixa e contam como `ana@email.com`. O código vai para o
  endereço digitado. A coluna `limit_key` guarda essa chave (revisão de
  segurança de 2026-11-30).

- Além desses, o SMS tem um orçamento para a API inteira (seção 3.8).

### 3.5 Armazenamento com hash

- Guarda `codigo_hash = HMAC-SHA256(chave, id_da_verificacao + ":" + codigo)`.
- **Por que não só SHA-256:** com 1 milhão de códigos possíveis, quem copiar o
  banco descobre qualquer código em milissegundos. Com HMAC, sem a chave (que
  fica numa variável de ambiente, `CODIGO_CHAVE`, fora do banco) o hash não
  serve para nada.
- **Por que não bcrypt ou Argon2:** eles deixam cada tentativa lenta para
  proteger senhas fracas. Aqui o código vive 10 minutos e a chave já resolve;
  ficar lento só gastaria CPU da API.
- Comparação com `hmac.Equal` (tempo constante).
- O `id` entra no HMAC para dois códigos iguais em verificações diferentes não
  terem o mesmo hash.
- O código **nunca** vai para o log da API em produção. No MVP local o
  enviador falso de SMS escreve o SMS no log de propósito (ver 4.2).

### 3.6 Confirmação sem corrida

A confirmação acontece numa transação com `SELECT ... FOR UPDATE` na linha da
verificação. Assim duas confirmações ao mesmo tempo (dois toques rápidos, ou
alguém tentando em paralelo) não passam das 5 tentativas nem usam o mesmo
código duas vezes.

### 3.7 Limpeza (LGPD)

Uma tarefa diária apaga verificações com mais de 24 horas. O limite por dia
usa só as últimas 24 horas, então nada se perde. Destino e IP são dados
pessoais e não precisam ficar mais que isso.

### 3.8 Orçamento de SMS

Os limites por destino e por IP não seguram quem tem muitos IPs (SMS
pumping). Por isso o SMS tem um orçamento para a API inteira
([decisão 0022](../decisoes/0022-orcamento-de-sms.md)):

- **200 SMS por hora e 1.000 por dia**, nas janelas que andam (a última hora
  e as últimas 24 horas). Contam todos os SMS gravados em `verifications`,
  inclusive os que falharam no provedor. O e-mail não entra.
- A conta é feita na mesma transação que grava o pedido, depois das travas do
  destino e do IP. Não há trava global: pedidos simultâneos podem passar
  juntos do último lugar, e o orçamento passa no máximo por eles.
- **Esgotado:** `503 send_failed`, com "Não conseguimos enviar o código agora.
  Tente de novo ou use o e-mail." O pedido não é gravado e não conta nos
  outros limites. Os limites por destino e por IP são conferidos antes: quem
  passou deles continua recebendo o `429` com o tempo de espera.
- **No log:** cada SMS gravado com o uso em 80% ou mais de uma janela
  escreve um aviso (`WARN`), e o que usa o último lugar (ou passa dele, com
  pedidos simultâneos) escreve um erro (`ERROR`). A cada envio, e não só no
  que cruza a marca, porque dois pedidos simultâneos podem pular o número
  exato.
- **Conversão:** de hora em hora, a API conta os celulares que receberam SMS
  entre 70 e 10 minutos atrás e quantos deles confirmaram um código. Com 20
  ou mais e menos de 30% confirmados, escreve um aviso no log.

## 4. Envio dos códigos

O MVP roda na máquina de quem desenvolve, sem gastar com SMS nem depender de
conta em provedor. Os dois enviadores ficam atrás de interfaces na Go, e a
escolha vem de variáveis de ambiente.

### 4.1 E-mail: Mailpit + go-mail

- **[Mailpit](https://mailpit.axllent.org)** num contêiner do
  `docker compose`, ao lado do PostgreSQL. Ele recebe qualquer e-mail por SMTP
  na porta `1025` e mostra numa página em `http://localhost:8025`. Nada sai
  para a internet. Tem API HTTP, então os testes de ponta a ponta podem ler o
  código de lá.
  - Escolhido em vez do **MailHog** porque o MailHog não recebe atualização
    desde 2020; o Mailpit é o substituto ativo e faz a mesma coisa.
- **[go-mail](https://github.com/wneessen/go-mail)** (`wneessen/go-mail`) para
  montar e mandar o e-mail na Go.
  - Escolhido em vez do `net/smtp` porque o pacote da biblioteca padrão está
    congelado e não monta a mensagem: texto e HTML juntos, acentos no assunto
    (`=?UTF-8?...`) e cabeçalhos ficariam por nossa conta. O go-mail faz isso,
    aceita `context` para cancelar, STARTTLS e login, e não puxa outras
    dependências.
  - Em produção é só trocar `SMTP_HOST` e as credenciais para o provedor
    (Amazon SES, Brevo, Resend ou o SMTP da faculdade). O código não muda.
- Textos com `text/template` e `html/template` da biblioteca padrão.

E-mail:

- **Assunto:** `Seu código da Rota da Luz: 123456`
- **Corpo:** "Seu código para entrar no app Rota da Luz é **123456**. Ele vale
  por 10 minutos. Se você não pediu, pode ignorar este e-mail."

### 4.2 SMS: simulação local e Zenvia em produção

- Interface `EnviadorDeSMS` com um método: `Enviar(ctx, para, texto) error`.
- No MVP, `sms.Console` escreve no log da API (`log/slog`) uma linha como
  `SMS para +55 12 9****-4567: Rota da Luz: seu codigo e 123456...`.
  Quem testa no emulador lê o código ali.
- Opcional, se ajudar quem testa: `sms.Mailpit` manda o SMS como e-mail para
  o Mailpit (`sms-5512991234567@sms.local`), e todos os códigos ficam na mesma
  página. É um arquivo pequeno; decidir na implementação.
- Para produção, o mesmo `Enviar` ganha uma implementação por provedor:
  - **Zenvia**: brasileira, cobra em real, boa entrega nas operadoras daqui.
    Primeira opção para a v1.
  - **Twilio** (Programmable Messaging): documentação melhor e bibliotecas
    prontas, mas cobra em dólar e sai mais caro por SMS no Brasil.
  - Não usar o **Twilio Verify** nem produtos parecidos que geram e conferem o
    código por conta própria: eles substituiriam esta especificação inteira e
    prenderiam o app num provedor. Aqui o provedor só entrega o texto.
- O texto do SMS fica **sem acento** de propósito: com acento o SMS passa a
  ter limite de 70 caracteres por mensagem, e sem acento cabe numa mensagem só
  (160):

  ```
  Rota da Luz: seu codigo e 123456. Vale por 10 min. Nao passe para ninguem.
  ```

  O Android e o iPhone reconhecem o código e oferecem para preencher sozinho
  (a tela já usa `AutofillHints.oneTimeCode`).

**Códigos em produção (#79).** A API usa o canal de
[SMS da Zenvia v2](https://zenvia.github.io/zenvia-openapi-spec/v2/#tag/SMS/paths/~1channels~1sms~1messages/post)
só para o login do app e do painel, após conferir os
[limites e o orçamento](../decisoes/0022-orcamento-de-sms.md). Não envia
avisos de SOS nem posições. Um pedido faz um único POST HTTPS para
`api.zenvia.com/v2/channels/sms/messages`, sem seguir redirecionamentos
nem repetir o envio se o resultado for incerto. O cabeçalho `X-API-TOKEN`
autentica a API. O JSON contém o identificador do remetente (`from`), o
celular com DDI e DDD, só números (`to`), e um texto em `contents`.

O HTTP 200 com a mensagem criada confirma **aceite**, não entrega no
aparelho. Resposta inválida, outro status ou falha de rede seguem a seção
4.4. Não registrar a credencial, o número, o código nem a resposta do
provedor, que pode repetir esses dados.

### 4.3 Configuração

| Variável          | MVP local                      | Produção                      |
| ----------------- | ------------------------------ | ----------------------------- |
| `SMS_PROVEDOR`    | `mailpit` ou `console`          | `zenvia`                      |
| `ZENVIA_API_TOKEN`| não usado                      | token da API (segredo)        |
| `ZENVIA_FROM`     | não usado                      | identificador da conta de SMS |
| `SMTP_HOST`       | `localhost`                    | do provedor                   |
| `SMTP_PORTA`      | `1025`                         | `587`                         |
| `SMTP_USUARIO`    | vazio                          | do provedor                   |
| `SMTP_SENHA`      | vazio                          | do provedor (segredo)         |
| `EMAIL_REMETENTE` | `nao-responda@rotadaluz.local` | do domínio da associação      |
| `CODIGO_CHAVE`    | qualquer texto                 | 32 bytes aleatórios (segredo) |

Em `APP_ENV=production`, a API **não sobe** sem `SMS_PROVIDER=zenvia`
e as duas variáveis da Zenvia. Em desenvolvimento, o provedor real é
recusado. Não há troca automática de provedor em caso de falha.

### 4.4 Falha no envio

No MVP o envio é feito na hora, com 10 s de limite. Se o provedor falhar, a
verificação fica como **falhou**, a API responde `503` e o app mostra "Não
conseguimos enviar o código agora. Tente de novo ou use o e-mail." A tentativa
conta no limite por hora, para ninguém usar falhas para burlar o limite. Fila
de envio (outbox) só se o volume pedir.

## 5. API

### `POST /v1/verificacoes`

Pede um código. Serve também para reenviar.

```json
{ "canal": "sms", "destino": "(12) 99123-4567", "finalidade": "entrar_app" }
```

`201`:

```json
{
  "id": "0b8e...",
  "canal": "sms",
  "destino_mascarado": "(12) 9****-4567",
  "expira_em": "2027-03-10T09:10:00Z",
  "reenviar_em": "2027-03-10T09:01:00Z"
}
```

A resposta é a mesma para quem já tem conta e para quem não tem: o fluxo é o
mesmo, e assim a API não revela quais números estão cadastrados.

### `POST /v1/verificacoes/{id}/confirmacao`

```json
{ "codigo": "123456" }
```

`200`: a sessão e `"cadastro_completo": true | false`.

### Erros

Todos com `{ "erro": "...", "mensagem": "..." }` e campos extras quando
fizer sentido. As mensagens seguem o tom da tela "Digite o código".

| HTTP | `erro`                       | Mensagem                                                              | Extra                  |
| ---- | ---------------------------- | --------------------------------------------------------------------- | ---------------------- |
| 422  | `celular_invalido` etc       | ver 2.3                                                               |                        |
| 429  | `aguarde_reenvio`            | Espere 0:42 para pedir outro código.                                  | `reenviar_em`          |
| 429  | `limite_de_envios`           | Você pediu muitos códigos. Tente de novo em 40 minutos.               | `tentar_de_novo_em`    |
| 503  | `falha_no_envio`             | Não conseguimos enviar o código agora. Tente de novo ou use o e-mail. |                        |
| 422  | `codigo_incorreto`           | Código errado. Você ainda tem 3 tentativas.                           | `tentativas_restantes` |
| 410  | `codigo_expirado`            | Este código venceu. Peça um novo.                                     |                        |
| 410  | `codigo_bloqueado`           | Você errou 5 vezes. Peça um novo código.                              |                        |
| 410  | `codigo_substituido`         | Você pediu um código mais novo. Use o último que chegou.              |                        |
| 410  | `codigo_usado`               | Este código já foi usado. Peça um novo.                               |                        |
| 404  | `verificacao_nao_encontrada` | Peça um novo código.                                                  |                        |

Com 1 tentativa restante: "Código errado. Você tem mais 1 tentativa."

## 6. O que muda na tela "Digite o código"

A tela já tem quase tudo. Quando a API existir:

- O destino mostrado vem de `destino_mascarado` da API.
- O relógio de reenvio começa de `reenviar_em` (hoje é fixo em 60 s, que é o
  mesmo valor).
- "Confirmar" chama a confirmação e mostra o erro da API no mesmo lugar das
  mensagens de hoje (`CampoDeCodigo.erro`, anel laranja e ícone).
- Com `codigo_expirado` ou `codigo_bloqueado`, a tela limpa as caixas e deixa
  o "Reenviar código" disponível na hora, sem esperar os 60 s. Na
  implementação, `codigo_usado` e `verificacao_nao_encontrada` fazem o mesmo:
  nos quatro casos o código digitado não serve mais. Com `codigo_incorreto`
  ou sem resposta, o código fica nas caixas para a pessoa corrigir ou tentar
  de novo.
- Com `falha_no_envio` na tela Entrar, a mensagem sugere o e-mail; o botão
  "Prefiro usar e-mail" já existe.
- Sugestão de design (não decidida): mostrar "O código vale por 10 minutos."
  embaixo do reenvio.

## 7. Fora deste escopo

- Sessão, tokens e renovação: [especificação da sessão](../sessao/README.md).
- Número de outros países.
- Fila de envio, troca automática de provedor e relatório de entrega.
- Captcha. Os limites por destino e por IP bastam para começar.
