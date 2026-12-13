# Sessão: contas, tokens e login do painel

Especificação do comportamento antes da implementação. Continua a
[verificação por código](../verificacao-por-codigo/README.md): lá o código é
pedido e conferido; aqui fica o que acontece depois que ele está certo.
Os diagramas UML estão em [diagramas.md](diagramas.md).

**Estado:** implementados na API a conta do app (seção 2), a abertura da
sessão do app na confirmação do código (3.1, 3.5 e `POST
/v1/verifications/{id}/confirmation`), com a limpeza das sessões, e as rotas
protegidas do app, com `GET /v1/me` (seção 7), a renovação com troca
(3.2 e `POST /v1/sessions/refresh`) e a saída (3.6 e
`DELETE /v1/sessions/current`). No app, a confirmação do código guarda o
par no `flutter_secure_storage` e o app reabre logado (3.3, em
`app/lib/sessao/`), e o `ClienteDaSessao` renova o par sozinho e segue a
regra de sem internet (3.4), e o Perfil tem "Sair deste celular" (3.6).
O painel usa senha, confirmação por SMS e cookie de sessão (seção 4).

**Nomes:** rotas, campos do JSON, valores, tabelas e variáveis de ambiente
aparecem já em inglês, como ficam na `api/` (regra do `CLAUDE.md`). O texto e
as mensagens de tela ficam em português.

## Resumo das decisões

| Assunto                  | Decisão                                                                                       |
| ------------------------ | --------------------------------------------------------------------------------------------- |
| Formato dos tokens       | opacos: 32 bytes de `crypto/rand` em base64url, com prefixo (`rdl_at_`, `rdl_rt_`, `rdl_ps_`) |
| Armazenamento            | só o SHA-256 do token; nunca o token em texto                                                 |
| App: token de acesso     | 1 hora, no cabeçalho `Authorization: Bearer`                                                  |
| App: token de renovação  | 90 dias sem uso, 1 ano no máximo; troca a cada renovação                                      |
| App: renovação repetida  | o anterior renova até o par novo ser usado e nos 2 min da troca; depois disso, reuso derruba  |
| App: onde guardar        | Keychain (iOS) e Keystore (Android), pelo `flutter_secure_storage`                            |
| Painel: sessão           | um cookie `HttpOnly`, `Secure`, `SameSite=Strict`; 8 h sem uso, 12 h no máximo                |
| Painel: senha            | Argon2id; depois dela, código por SMS para o celular cadastrado                               |
| Painel: limites do login | 5 senhas erradas por e-mail em 15 min; 20 por IP por hora                                     |
| Sessões por conta        | até 5 sessões do app por conta; a 6ª derruba a mais antiga                                    |
| Sem internet             | falta de rede nunca tira o peregrino da conta, e perder a sessão nunca bloqueia o SOS         |

## 1. Por que tokens opacos e não JWT

O token é só um número aleatório; a API procura o hash dele no banco a cada
pedido.

- **Revogar é na hora.** Celular perdido, alguém da equipe que sai da
  associação, conta apagada (LGPD): basta marcar a sessão no banco. Com JWT o
  token continua valendo até vencer, ou a API precisaria de uma lista de
  bloqueio, que é o mesmo banco de volta.
- **Uma chave a menos.** JWT pede uma chave de assinatura para guardar,
  trocar e nunca vazar. O token opaco não assina nada.
- **O custo é pequeno.** A associação tem centenas de peregrinos por mês, não
  milhões. Uma busca por índice no PostgreSQL por pedido não pesa.

Se um dia a API tiver muitas instâncias e o banco virar gargalo, um JWT curto
de acesso pode entrar no lugar do token de acesso sem mudar o resto.

### Formato

- 32 bytes de `crypto/rand`, em base64url sem `=`, com um prefixo que diz o
  tipo: `rdl_at_` (acesso do app), `rdl_rt_` (renovação do app) e `rdl_ps_`
  (sessão do painel). O prefixo ajuda a achar um token vazado num log ou num
  repositório, e a API recusa na hora um token do tipo errado.
- O banco guarda `SHA-256(token)`. Diferente do código de 6 números, o token
  tem 256 bits: não dá para descobrir pelo hash, então não precisa de HMAC nem
  de chave.
- Os tokens **nunca** vão para o log, nem em desenvolvimento.

## 2. Contas do app

A confirmação certa de um código com `purpose = app_login` encontra ou cria a
conta ligada ao destino, na mesma transação da confirmação:

- Destino é celular: procura `accounts.phone`. Destino é e-mail: procura
  `accounts.email`. Não achou: cria a conta só com aquele campo.
- `profile_complete` começa `false`. Quem liga para `true` é o
  [cadastro](../cadastro/README.md) (nome, CPF, contato de emergência e modo
  de fazer a rota).
- Quem entra uma vez pelo celular e outra pelo e-mail fica com **duas
  contas**. Juntar os dois destinos numa conta só (o perfil ganha "adicionar
  e-mail") fica para depois; até lá, a tela Entrar continua sugerindo o
  celular primeiro.

Como na verificação, a resposta é a mesma para conta nova e conta antiga,
fora o `profile_complete`: quem já confirmou o código prova que é dono do
destino, então não há o que esconder dele.

## 3. Sessão do app

### 3.1 Dois tokens

- **Acesso** (`rdl_at_`): vale **1 hora**. Vai em todo pedido, no cabeçalho
  `Authorization: Bearer rdl_at_...`.
- **Renovação** (`rdl_rt_`): só serve para pedir um par novo em
  `POST /v1/sessions/refresh`. Vence com **90 dias sem uso**, e a sessão
  termina de qualquer jeito **1 ano** depois do login.

O token de acesso curto limita o estrago de um token que vaze num pedido (um
proxy, um log de fora). O de renovação é longo porque o peregrino passa dias
na rota sem sinal: 90 dias cobre a preparação, a caminhada e a volta sem
pedir o código de novo.

### 3.2 Renovação com troca

Cada renovação devolve um par novo e o token de renovação usado deixa de
valer. Assim, se alguém copiou o token de renovação, a cópia e o original
disputam a mesma sessão e o roubo aparece:

- Chegou o token de renovação **atual**: gera o par novo, guarda o hash do
  atual como **anterior** com a hora da troca.
- Chegou o token **anterior** e o par novo **nunca foi usado** (nenhum
  pedido com o token de acesso dele): gera outro par e não derruba nada, não
  importa quanto tempo passou. É o caso comum de rede ruim: o app pediu, a
  resposta se perdeu no caminho e ele pediu de novo com o token antigo, talvez
  horas depois, quando o sinal voltou.
- Chegou o token anterior até **2 minutos** depois da troca, mesmo com o par
  novo já usado: também gera outro par. Cobre dois pedidos do app que se
  cruzam.
- Chegou o token anterior **depois dos 2 minutos** e o par novo **já foi
  usado**: o app recebeu a troca, então alguém está usando uma cópia. A sessão
  é **revogada** (`refresh_reuse`) e as duas pontas precisam entrar de novo
  (`401 session_revoked`).
- Chegou um token que não é o atual nem o anterior de nenhuma sessão (mais
  velho, inventado ou de uma sessão apagada): `401 invalid_refresh_token`. O
  banco guarda só o anterior, então um token de duas trocas atrás cai aqui.

A troca acontece numa transação com `SELECT ... FOR UPDATE` na linha da
sessão, como na confirmação do código: duas renovações ao mesmo tempo não
geram dois pares válidos.

O primeiro pedido com cada token de acesso grava `access_used_at` na sessão,
e cada par novo volta o campo a nulo. É a prova de que o app recebeu o par:
logo depois de uma renovação o app manda o pedido que estava esperando com o
token de acesso novo (seção 3.4).

Isso é uma troca consciente: quem roubar o token anterior e usar antes de o
app usar o par novo (ou nos 2 minutos) consegue um par. O pedido repetido
guarda o hash do par que ele tirou do lugar (`orphaned_refresh_hash`); quando
o app do peregrino renova com esse par, as duas pontas tinham o anterior, e a
sessão é revogada (`refresh_reuse`, `401 session_revoked`), derrubando também
quem usou a cópia ([decisão 0020](../decisoes/0020-reuso-no-pedido-repetido.md)). Sem essa regra, um
peregrino que perdeu a resposta da renovação e ficou sem sinal seria tirado da
conta no meio da rota, o que é pior, e contraria a regra da seção 3.4.

### 3.3 Onde o app guarda

- Os dois tokens no `flutter_secure_storage`: Keychain no iOS e cifrados com
  uma chave do Keystore no Android. Nunca no `shared_preferences`.
- No iOS, com acesso `first_unlock_this_device`: o app lê os tokens em
  segundo plano (envio de posição, fila de carimbos) depois do primeiro
  desbloqueio, e o backup do iCloud não leva os tokens para outro aparelho.
- Junto, o app guarda quando cada token vence, para renovar antes.

Decisões tomadas na implementação:

- O par, os prazos, o id da conta e o `profile_complete` vão juntos, em JSON,
  numa chave só do cofre. Uma gravação só troca tudo: o app nunca fica com o
  token de acesso de um par e o de renovação de outro.
- O app lê o cofre antes da primeira tela. Com a sessão aberta, Boas-vindas,
  Entrar e "Digite o código" levam para dentro: ao cadastro, se a conta
  ainda não passou por ele, ou ao Caminho.
- Se o cofre não abre na leitura (no Android, a chave do Keystore pode se
  perder), o app começa sem sessão e a pessoa entra de novo com o código.
  Se não abre na gravação, a sessão vale só até o app fechar, em vez de
  perder o código que a pessoa acabou de confirmar.

### 3.4 Comportamento sem internet

A regra que manda em tudo: **falta de internet nunca tira o peregrino da
conta**. Só uma resposta da API dizendo que a sessão acabou faz isso.

- Sem rede, o app não faz pedido nenhum, então o token de acesso vencido não
  importa. Quando a rede volta, renova antes do primeiro pedido.
- Com rede, renova sozinho quando faltam menos de 5 minutos para o acesso
  vencer.
- O app grava o par novo no `flutter_secure_storage` **antes** de usar o
  token de acesso dele. Se usasse antes e o app fechasse no meio, ficaria só
  com o token anterior e o par novo já marcado como usado.
- Recebeu `401 unauthorized` num pedido: renova **uma vez** e repete o
  pedido. Se vários pedidos recebem `401` ao mesmo tempo, só uma renovação sai
  e os outros esperam por ela.
- A renovação falhou por rede (sem resposta, tempo esgotado, `5xx`): guarda
  os tokens e tenta de novo depois. Não sai da conta.
- A renovação respondeu `401` (`session_expired`, `session_revoked` ou
  `invalid_refresh_token`): apaga os tokens e abre **Entrar** com "Sua sessão
  terminou. Entre de novo com o código." O pacote offline e as preferências
  ficam no celular. O que estava na fila para enviar (carimbos, por exemplo)
  espera o próximo login e só sai se for a mesma conta.
- **O SOS não depende da sessão.** O botão e os números de emergência
  aparecem sempre, com ou sem sessão. Como o alerta chega à associação sem
  uma sessão válida é assunto da especificação do SOS; esta só garante que
  nada aqui esconde ou trava o botão.

Decisões tomadas na implementação (`app/lib/sessao/cliente_da_sessao.dart`):

- A renovação dos 5 minutos acontece antes do próximo pedido, e não num
  relógio à parte: sem pedido, não há o que renovar. Assim "quando a rede
  volta, renova antes do primeiro pedido" sai de graça.
- Se a renovação dos 5 minutos falha por rede e o token de acesso ainda não
  venceu, o pedido vai com ele. Com o token vencido, o pedido nem sai.
- Um pedido que recebe `401` com um token que outro pedido já trocou usa o
  par novo, sem renovar de novo.
- Um segundo `401` logo depois da renovação volta para quem pediu e não
  tira ninguém da conta: só o `401` da renovação faz isso.
- Com a sessão terminada pela API, o app volta para Entrar de qualquer tela,
  menos do SOS, de "Alerta enviado" e dos primeiros socorros.

### 3.5 Vários aparelhos

- Entrar em outro celular cria outra sessão; a primeira continua valendo.
- Até **5 sessões** ativas por conta. Ao criar a 6ª, a API revoga a que foi
  usada há mais tempo (`too_many_sessions`). Ninguém faz a rota com 6
  aparelhos; o limite só evita sessões esquecidas acumulando.

### 3.6 Sair

- `DELETE /v1/sessions/current` com o token de acesso revoga a sessão
  (`logout`) e responde `204`. O app apaga os tokens mesmo que o pedido falhe
  por falta de rede: sair tem que funcionar offline, e a sessão esquecida vence
  sozinha em 90 dias.
- No app, "Sair deste celular" fica no fim do Perfil, com confirmação,
  avisando que o pacote offline continua baixado. Ainda não está no desenho
  das telas.

Decisões tomadas na implementação (`ClienteDaSessao.sair`):

- O app espera a resposta do `DELETE` por até 5 segundos e, com ou sem ela,
  apaga os tokens e a cópia do perfil e volta para Boas-vindas. Com sinal
  fraco, a pessoa não fica presa esperando a API.
- Com o token de acesso já vencido, o app não renova só para sair: apaga e
  deixa a sessão vencer sozinha. Renovar para depois revogar gastaria rede
  e trocaria o par à toa.

## 4. Login do painel

O painel é usado pela equipe da associação num navegador, muitas vezes no
mesmo computador o dia todo para acompanhar os SOS. A tela já existe
(`painel/src/telas/entrar/TelaEntrar.tsx`): e-mail, senha e o aviso "Depois
da senha, enviamos um código para o seu celular."

### 4.1 Usuários do painel

- Tabela própria, `panel_users`, separada das contas dos peregrinos: nome,
  e-mail (em minúsculas, único), celular (E.164, obrigatório, recebe o
  código), hash da senha e `disabled_at`.
- No MVP quem cria e desativa usuários é um comando da API (`go run
./cmd/admin`), não uma tela. Papéis (quem libera certificado, quem só vê)
  ficam para a especificação do painel.
- Desativar um usuário revoga na hora todas as sessões dele
  (`user_disabled`).

### 4.2 Senha

- Hash com **Argon2id** (`golang.org/x/crypto/argon2`), com os parâmetros
  mínimos da OWASP: 19 MiB de memória, 2 passadas, 1 linha. Guardado no
  formato PHC (`$argon2id$v=19$m=19456,t=2,p=1$sal$hash`), assim dá para
  subir os parâmetros depois e refazer o hash no próximo login certo.
- Pelo menos 12 caracteres, sem outras regras de composição (orientação do
  NIST SP 800-63B). O comando de criar usuário confere.
- E-mail que não existe, usuário desativado e senha errada dão **a mesma
  resposta**, e a API calcula um Argon2id de mentira quando o e-mail não
  existe, para o tempo de resposta não entregar quem tem cadastro.
- "Esqueci a senha" fica fora deste escopo: no MVP, quem administra troca a
  senha pelo comando.

### 4.3 Os dois passos

1. `POST /v1/panel/login` com e-mail e senha. Certo: a API cria uma
   verificação `panel_login` ligada àquele usuário (`panel_user_id`), manda o
   código por SMS para o celular dele e devolve o mesmo formato do pedido de
   código (`verification_id`, `masked_destination`, `expires_at`,
   `resend_at`). Valem a espera de 60 s e os limites de envio da verificação.
2. `POST /v1/panel/login/confirmation` com `verification_id` e `code`. A
   conferência é a da verificação (5 tentativas, 10 minutos, `FOR UPDATE`).
   Certo: cria a sessão do painel e manda o cookie.

Reenviar o código é chamar o passo 1 de novo. O painel guarda a senha só na
memória da página enquanto a tela do código está aberta, e esquece ao
confirmar ou sair dela.

**Mudança no que já existe:** `POST /v1/verifications` aceitava
`purpose = panel_login` de qualquer um. Desde a revisão de segurança de
2026-11-30, essa rota recusa `panel_login` (`400 invalid_request`): uma verificação do
painel só nasce depois da senha certa, e a confirmação dela só vale pela rota
do painel. Sem isso, quem soubesse o celular de alguém da equipe pediria
códigos para ele sem saber a senha. Da mesma forma, a confirmação do app
(`POST /v1/verifications/{id}/confirmation`) responde
`404 verification_not_found` para uma verificação `panel_login`.

### 4.4 Cookie

- Nome `__Host-rdl_session`, com `HttpOnly`, `Secure`, `SameSite=Strict`,
  `Path=/` e sem `Domain`. O JavaScript do painel nunca vê o token.
- Sem `Max-Age`: o cookie some quando o navegador fecha, e a validade de
  verdade quem decide é o banco.
- **8 horas sem uso** derrubam a sessão; **12 horas** depois do login ela
  termina de qualquer jeito (um turno de trabalho). Cada pedido conta como
  uso; a API grava `last_used_at` no máximo uma vez por minuto para não
  escrever no banco a cada pedido.
- Em `development` (`http://localhost`) o cookie se chama `rdl_session` e
  mantém `Secure`. Use um navegador que aceite cookies seguros em localhost
  ou configure HTTPS local. Fora de localhost a origem exige HTTPS.
- No computador, o Vite repassa `/v1` para a API (`server.proxy`), assim o
  painel e a API ficam na mesma origem e não precisa de CORS.

### 4.5 Pedidos de outro site (CSRF)

- `SameSite=Strict` já impede que outro site mande o cookie.
- Além disso, todo pedido que muda algo (`POST`, `PUT`, `PATCH`, `DELETE`) com
  o cookie do painel precisa ter o cabeçalho `Origin` igual ao endereço do
  painel (`PANEL_ORIGIN`); senão, `403 forbidden_origin`. E, como a rota de
  verificações, só aceita `Content-Type: application/json`.

### 4.6 Limites do login

- **5 senhas erradas por e-mail em 15 minutos** e **20 por IP por hora**.
  Passou: `429 too_many_logins` com `retry_at`, antes de conferir a senha.
- Cada tentativa (certa ou errada) fica em `panel_login_attempts`: e-mail
  digitado, usuário (quando existe), IP, resultado e hora. É dali que saem os
  limites e o "Cada acesso fica registrado" da tela. Guardado por **90 dias**
  (prazo a confirmar com a associação).
- O IP segue a regra da verificação: só da conexão, IPv6 pela rede /64.

### 4.7 Sair do painel

`POST /v1/panel/logout` revoga a sessão, apaga o cookie (`Max-Age=0`) e
responde `204`. É o botão "Sair do painel" que já está na casca do painel.

## 5. Estados da sessão

Gravados: `active` e `revoked` (com o motivo). "Vencida" não é gravado: é
`active` com algum prazo no passado, como o "expirado" da verificação.

| Motivo da revogação | Quando                                                                          |
| ------------------- | ------------------------------------------------------------------------------- |
| `logout`            | a pessoa saiu (app ou painel)                                                   |
| `refresh_reuse`     | token de renovação anterior usado depois dos 2 minutos, com o par novo já usado |
| `too_many_sessions` | a conta abriu a 6ª sessão do app                                                |
| `user_disabled`     | o usuário do painel foi desativado                                              |
| `account_deleted`   | a conta do peregrino foi apagada (LGPD)                                         |

Todos os prazos são medidos pelo relógio do PostgreSQL (`now()`), como na
verificação.

## 6. Banco

Uma tabela de sessões para o app e o painel, com uma coluna para cada tipo de
dono:

- `accounts`: `id`, `phone` (único, pode ser nulo), `email` (único, pode ser
  nulo), `profile_complete`, `last_seen_at` (código confirmado ou renovação),
  `created_at`. `CHECK` de que tem celular ou e-mail.
- `panel_users`: `id`, `name`, `email` (único), `phone`, `password_hash`,
  `created_at`, `disabled_at`.
- `sessions`: `id`, `audience` (`app` ou `panel`), `account_id` ou
  `panel_user_id` (`CHECK`: exatamente um, de acordo com `audience`),
  `token_hash` (acesso do app ou cookie do painel, único),
  `token_expires_at`, `access_used_at` (primeiro uso do token de acesso
  atual, só app), `refresh_hash` (único, só app), `refresh_expires_at`,
  `previous_refresh_hash`, `rotated_at`, `expires_at` (o prazo máximo),
  `last_used_at`, `created_at`, `ip`, `user_agent`, `revoked_at`,
  `revoked_reason`.
- `panel_login_attempts`: `id`, `email`, `panel_user_id` (pode ser nulo),
  `ip`, `success`, `created_at`.
- `verifications` ganha `panel_user_id` (nulo no app): é ele que liga o
  código ao passo da senha.

O `ip` e o `user_agent` servem para uma futura tela "seus aparelhos" e para a
auditoria do painel.

### Limpeza (LGPD)

A tarefa que já roda a cada hora na API passa a apagar também:

- sessões vencidas ou revogadas há mais de **30 dias**;
- tentativas de login do painel com mais de **90 dias**;
- contas sem uso há **2 anos**, com o perfil e as sessões
  ([cadastro](../cadastro/README.md), seção 5).

Apagar uma conta revoga as sessões dela na mesma transação.

## 7. API

### `POST /v1/verifications/{id}/confirmation`

Confirma o código do app (seção 3.6 da verificação) e abre a sessão.

```json
{ "code": "123456" }
```

`200`:

```json
{
  "access_token": "rdl_at_...",
  "access_expires_at": "2027-03-10T10:01:00Z",
  "refresh_token": "rdl_rt_...",
  "refresh_expires_at": "2027-06-08T09:01:00Z",
  "account": { "id": "5f1c...", "profile_complete": false }
}
```

Os erros do código (incorreto, expirado, bloqueado, substituído, usado, não
encontrado) são os da seção 5 da verificação.

### `GET /v1/me`

Com `Authorization: Bearer rdl_at_...`. `200`, com `Cache-Control: no-store`:

```json
{
  "account": {
    "id": "5f1c...",
    "phone": "+5512991234567",
    "email": null,
    "profile_complete": false
  }
}
```

`phone` (E.164) ou `email` vem `null`, conforme o destino que criou a conta.
O perfil do cadastro entra ao lado de `account` quando existir.

### `POST /v1/sessions/refresh`

```json
{ "refresh_token": "rdl_rt_..." }
```

`200`: o mesmo formato da confirmação. Não pede o token de acesso: ele pode
já ter vencido.

### `DELETE /v1/sessions/current`

Com `Authorization: Bearer rdl_at_...`. `204`.

### `POST /v1/panel/login`

```json
{ "email": "equipe@rotadaluz.org.br", "password": "..." }
```

`200`:

```json
{
  "verification_id": "0b8e...",
  "masked_destination": "(12) 9****-4567",
  "expires_at": "2027-03-10T09:10:00Z",
  "resend_at": "2027-03-10T09:01:00Z"
}
```

### `POST /v1/panel/login/confirmation`

```json
{ "verification_id": "0b8e...", "code": "123456" }
```

`200` com `Set-Cookie: __Host-rdl_session=rdl_ps_...` e o usuário:

```json
{ "user": { "id": "7a2d...", "name": "Ana Souza" } }
```

### `POST /v1/panel/logout`

Com o cookie. `204` e o cookie apagado.

### Rotas protegidas

- Do app: `Authorization: Bearer rdl_at_...`. Sem ele, ou com um token
  vencido, revogado ou desconhecido: `401 unauthorized`, sempre a mesma
  resposta, e o cabeçalho `WWW-Authenticate: Bearer`. Um token sem o formato
  de `rdl_at_` é recusado sem ir ao banco. Se o banco não responde, a API
  devolve `500 internal_error`, e não `401`: só uma resposta dizendo que a
  sessão acabou tira o peregrino da conta (seção 3.4).
- Conferir o token de acesso só lê o banco, fora o primeiro pedido com cada
  token, que grava `access_used_at` (seção 3.2): uma escrita por hora de uso,
  no máximo. O `last_used_at` da sessão do app muda na confirmação e na
  renovação, que o app faz a cada hora enquanto está em uso; é o bastante
  para escolher a sessão usada há mais tempo (seção 3.5) sem gravar a cada
  pedido.
- Do painel: o cookie. Sem ele ou inválido: `401 unauthorized`, e o painel
  volta para `/entrar`.
- Um token do app não abre rota do painel, e o cookie do painel não abre rota
  do app.

### Erros

Todos com `{ "error": "...", "message": "..." }`, como na verificação.

| HTTP | `error`                 | Mensagem                                         | Extra      |
| ---- | ----------------------- | ------------------------------------------------ | ---------- |
| 401  | `unauthorized`          | Entre de novo para continuar.                    |            |
| 401  | `invalid_refresh_token` | Sua sessão terminou. Entre de novo com o código. |            |
| 401  | `session_expired`       | Sua sessão terminou. Entre de novo com o código. |            |
| 401  | `session_revoked`       | Sua sessão terminou. Entre de novo com o código. |            |
| 401  | `invalid_credentials`   | E-mail ou senha incorretos.                      |            |
| 403  | `forbidden_origin`      | Pedido recusado.                                 |            |
| 429  | `too_many_logins`       | Muitas tentativas. Tente de novo em 15 minutos.  | `retry_at` |

Os três `401` da renovação dizem a mesma coisa à pessoa; o `error` diferente
serve para o log do app e para os testes.

## 8. Configuração

| Variável       | MVP local               | Produção                        |
| -------------- | ----------------------- | ------------------------------- |
| `PANEL_ORIGIN` | `http://localhost:5173` | o endereço do painel, com HTTPS |

Os prazos (1 h, 90 dias, 8 h, 12 h) ficam no código, como os da verificação,
não em variáveis de ambiente.

## 9. Fora deste escopo

- O cadastro (o que faz `profile_complete` virar `true`) e a rota que devolve
  o perfil: estão na [especificação do cadastro](../cadastro/README.md).
- Juntar celular e e-mail na mesma conta.
- "Esqueci a senha" e a tela de usuários no painel; papéis e permissões.
- Tela "seus aparelhos" para derrubar outras sessões.
- Como o SOS chega à associação sem sessão (especificação do SOS).
- Entrar com Google ou Apple.
