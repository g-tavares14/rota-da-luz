# Sessão: diagramas UML

Diagramas da [especificação](README.md), em Mermaid (o GitHub desenha na
própria página). Rotas, campos e tabelas em inglês, como na `api/`.

1. [Sequência: entrar no app](#1-sequência-entrar-no-app)
2. [Sequência: renovar a sessão do app](#2-sequência-renovar-a-sessão-do-app)
3. [Pedidos do app com o token](#3-pedidos-do-app-com-o-token)
4. [Sequência: entrar no painel](#4-sequência-entrar-no-painel)
5. [Estados da sessão](#5-estados-da-sessão)
6. [Tabelas no PostgreSQL](#6-tabelas-no-postgresql)

## 1. Sequência: entrar no app

Continua o diagrama 3 da verificação a partir do código certo.

```mermaid
sequenceDiagram
  autonumber
  actor P as Peregrino
  participant App as App (TelaCodigo)
  participant H as API: rotas HTTP
  participant V as Verificação
  participant S as Sessões
  participant DB as PostgreSQL

  P->>App: digita os 6 números e toca "Confirmar"
  App->>H: POST /v1/verifications/{id}/confirmation {code}
  H->>V: Confirm(ctx, id, code, app_login)
  V->>DB: BEGIN e SELECT ... FOR UPDATE na verificação
  Note over V,DB: tentativas, prazo e HMAC como na verificação
  V->>DB: status = confirmed
  V->>S: abrir sessão para o destino (mesma transação)
  S->>DB: busca accounts pelo celular ou e-mail
  alt não existe
    S->>DB: INSERT accounts (profile_complete = false)
  end
  S->>DB: conta sessões ativas da conta
  opt já tem 5
    S->>DB: revoga a usada há mais tempo (too_many_sessions)
  end
  S->>S: sorteia rdl_at_ e rdl_rt_ (crypto/rand)
  S->>DB: INSERT sessions com SHA-256 dos dois
  S->>DB: COMMIT
  S-->>H: tokens e conta
  H-->>App: 200 {access_token, refresh_token, prazos, account}
  App->>App: guarda no Keychain / Keystore
  alt profile_complete
    App-->>P: vai para o Caminho
  else conta nova ou incompleta
    App-->>P: vai para o Cadastro, passo 1
  end
```

## 2. Sequência: renovar a sessão do app

```mermaid
sequenceDiagram
  autonumber
  participant App as App
  participant H as API: rotas HTTP
  participant S as Sessões
  participant DB as PostgreSQL

  App->>H: POST /v1/sessions/refresh {refresh_token}
  H->>S: Refresh(ctx, token)
  S->>S: hash = SHA-256(token)
  S->>DB: BEGIN e SELECT ... FOR UPDATE<br/>WHERE refresh_hash = hash OR previous_refresh_hash = hash

  alt nenhuma sessão
    S-->>H: ErrInvalidRefreshToken
    H-->>App: 401 invalid_refresh_token
  else revogada ou vencida
    S-->>H: ErrSessionRevoked / ErrSessionExpired
    H-->>App: 401 session_revoked / session_expired
  else é o token atual
    S->>S: sorteia novo par
    S->>DB: previous_refresh_hash = hash, rotated_at = now()<br/>novos token_hash e refresh_hash, access_used_at = nulo
    S->>DB: COMMIT
    H-->>App: 200 com o par novo
  else é o anterior e (access_used_at é nulo ou rotated_at > now() - 2 min)
    Note over S: a resposta da troca anterior se perdeu,<br/>talvez horas antes (sem sinal)
    S->>S: sorteia novo par
    S->>DB: troca de novo (o anterior continua o mesmo)<br/>access_used_at = nulo
    S->>DB: COMMIT
    H-->>App: 200 com o par novo
  else é o anterior, depois dos 2 min, com o par novo já usado
    Note over S: o app recebeu a troca:<br/>alguém tem uma cópia
    S->>DB: revoked_at = now(), revoked_reason = refresh_reuse
    S->>DB: COMMIT
    H-->>App: 401 session_revoked
  end
```

## 3. Pedidos do app com o token

Como o cliente HTTP do app decide entre renovar, tentar de novo e sair. A
regra: só uma resposta da API tira o peregrino da conta, nunca a falta de
rede.

```mermaid
flowchart TD
  pedido(["Pedido para a API"]) --> rede{"Tem internet?"}
  rede -- "não" --> fila["Guarda na fila<br/>(tokens intactos)"]
  rede -- "sim" --> perto{"Acesso vence<br/>em menos de 5 min?"}
  perto -- "sim" --> renovar
  perto -- "não" --> envia["Envia com<br/>Authorization: Bearer"]
  envia -- "2xx, 4xx, 5xx" --> fim(["Resposta para a tela"])
  envia -- "401 unauthorized<br/>(primeira vez)" --> renovar["POST /v1/sessions/refresh<br/>uma por vez; os outros esperam"]
  envia -- "401 de novo<br/>depois de renovar" --> sair
  renovar -- "200" --> guarda["Guarda o par novo"] --> envia
  renovar -- "sem resposta ou 5xx" --> fila
  renovar -- "401" --> sair["Apaga os tokens<br/>pacote offline fica"]
  sair --> entrar(["Entrar:<br/>Sua sessão terminou."])
  fila -- "a rede volta" --> perto

  sos(["Botão SOS"]):::sempre
  classDef sempre stroke-width:3px
```

O botão SOS fica fora do fluxo de propósito: aparece com ou sem sessão.

## 4. Sequência: entrar no painel

```mermaid
sequenceDiagram
  autonumber
  actor E as Equipe
  participant Pn as Painel (TelaEntrar)
  participant H as API: rotas do painel
  participant L as Login do painel
  participant V as Verificação
  participant DB as PostgreSQL
  participant SMS as Enviador de SMS

  E->>Pn: e-mail e senha, toca "Entrar"
  Pn->>H: POST /v1/panel/login {email, password}
  H->>L: Login(ctx, email, senha, ip)
  L->>DB: tentativas erradas do e-mail (15 min) e do IP (1 h)
  alt passou do limite
    L-->>H: ErrTooManyLogins
    H-->>Pn: 429 too_many_logins {retry_at}
  else dentro do limite
    L->>DB: busca panel_users pelo e-mail
    L->>L: Argon2id (de mentira se o e-mail não existe)
    L->>DB: INSERT panel_login_attempts
    alt senha errada, e-mail desconhecido ou usuário desativado
      L-->>H: ErrInvalidCredentials
      H-->>Pn: 401 invalid_credentials
    else senha certa
      L->>V: pedir código panel_login para o celular do usuário
      V->>DB: INSERT verifications (panel_user_id)
      V->>SMS: Send(celular, texto com o código)
      H-->>Pn: 200 {verification_id, masked_destination, resend_at}
      Pn-->>E: tela do código
      E->>Pn: digita os 6 números
      Pn->>H: POST /v1/panel/login/confirmation {verification_id, code}
      H->>V: Confirm(ctx, id, code, panel_login)
      V->>DB: FOR UPDATE, confere e marca confirmed
      V->>DB: INSERT sessions (audience = panel)
      H-->>Pn: 200 {user} + Set-Cookie __Host-rdl_session (HttpOnly)
      Pn-->>E: Visão geral
    end
  end
```

## 5. Estados da sessão

"Vencida" não é gravada: é `active` com algum prazo no passado.

```mermaid
stateDiagram-v2
  direction LR
  [*] --> ativa: código certo<br/>(app ou painel)

  ativa --> ativa: renovação (app)<br/>uso (painel)
  ativa --> vencida: 90 dias sem renovar ou 1 ano (app)<br/>8 h sem uso ou 12 h (painel)
  ativa --> revogada: logout, refresh_reuse,<br/>too_many_sessions, user_disabled,<br/>account_deleted

  vencida --> [*]
  revogada --> [*]

  note right of vencida
    A limpeza apaga sessões vencidas
    ou revogadas há mais de 30 dias.
  end note
```

## 6. Tabelas no PostgreSQL

```mermaid
erDiagram
  ACCOUNTS ||--o{ SESSIONS : "tem"
  PANEL_USERS ||--o{ SESSIONS : "tem"
  PANEL_USERS ||--o{ VERIFICATIONS : "pediu (panel_login)"
  PANEL_USERS |o--o{ PANEL_LOGIN_ATTEMPTS : "tentou"

  ACCOUNTS {
    uuid id PK
    text phone UK "E.164, pode ser nulo"
    text email UK "minúsculas, pode ser nulo"
    boolean profile_complete "default false"
    timestamptz last_seen_at "código confirmado ou renovação"
    timestamptz created_at
  }

  PANEL_USERS {
    uuid id PK
    text name
    text email UK "minúsculas"
    text phone "E.164, recebe o código"
    text password_hash "Argon2id, formato PHC"
    timestamptz created_at
    timestamptz disabled_at "nulo se ativo"
  }

  SESSIONS {
    uuid id PK
    text audience "app | panel"
    uuid account_id FK "só app"
    uuid panel_user_id FK "só painel"
    bytea token_hash UK "SHA-256 do acesso ou do cookie"
    timestamptz token_expires_at
    timestamptz access_used_at "só app; primeiro uso do acesso atual"
    bytea refresh_hash UK "só app"
    timestamptz refresh_expires_at "só app"
    bytea previous_refresh_hash "só app"
    timestamptz rotated_at "só app"
    timestamptz expires_at "prazo máximo"
    timestamptz last_used_at
    timestamptz created_at
    inet ip
    text user_agent
    timestamptz revoked_at
    text revoked_reason
  }

  VERIFICATIONS {
    uuid id PK
    uuid panel_user_id FK "novo; nulo no app"
  }

  PANEL_LOGIN_ATTEMPTS {
    bigint id PK
    text email "como foi digitado, em minúsculas"
    uuid panel_user_id FK "nulo se o e-mail não existe"
    inet ip
    boolean success
    timestamptz created_at
  }
```

Índices e regras:

- Índice único parcial em `previous_refresh_hash` (só onde não é nulo), para
  a renovação achar a sessão pelo token anterior.
- `CHECK ((audience = 'app') = (account_id IS NOT NULL))` e o mesmo para
  `panel` e `panel_user_id`.
- `(account_id) WHERE revoked_at IS NULL`: contar as sessões ativas da conta.
- `(email, created_at DESC)` e `(ip, created_at DESC)` em
  `panel_login_attempts`, para os limites.
- `CHECK (phone IS NOT NULL OR email IS NOT NULL)` em `accounts`.
- `VERIFICATIONS` aparece só com a coluna nova; o resto está no diagrama 6 da
  verificação.
