# Cadastro: diagramas UML

Diagramas da [especificação](README.md), em Mermaid (o GitHub desenha na
própria página). Rotas, campos e tabelas em inglês, como na `api/`.

1. [Sequência: cadastro de uma conta nova](#1-sequência-cadastro-de-uma-conta-nova)
2. [O botão Continuar](#2-o-botão-continuar)
3. [Tabelas no PostgreSQL](#3-tabelas-no-postgresql)

## 1. Sequência: cadastro de uma conta nova

Continua o diagrama 1 da sessão a partir de "vai para o Cadastro, passo 1".

```mermaid
sequenceDiagram
  autonumber
  actor P as Peregrino
  participant App as App (TelaCadastro)
  participant H as API: rotas HTTP
  participant C as Cadastro
  participant DB as PostgreSQL

  P->>App: preenche nome, documento, contato e modo e toca "Continuar"
  App->>App: confere os campos com as regras da seção 1
  App->>H: PUT /v1/me/profile (Bearer rdl_at_...)
  H->>H: requireApp: acha a sessão e a conta
  H->>C: SaveProfile(ctx, conta, perfil)
  C->>C: normaliza e confere (nome, documento, contato, modo)
  alt algum campo inválido
    C-->>H: erros por campo
    H-->>App: 422 invalid_profile {fields}
    App-->>P: mostra a mensagem embaixo de cada campo
  else tudo certo
    C->>C: cifra o documento (DOCUMENT_KEY) e monta a máscara
    C->>DB: BEGIN
    C->>DB: INSERT profiles ... ON CONFLICT (account_id) DO UPDATE
    C->>DB: UPDATE accounts SET profile_complete = true
    C->>DB: COMMIT
    C-->>H: conta e perfil
    H-->>App: 200 {account, profile}
    App->>App: guarda a cópia do perfil (documento no Keychain/Keystore)
    App-->>P: passo 2, Permissões
  end
```

## 2. O botão Continuar

Vale para o primeiro cadastro e para a edição no Perfil. Só uma resposta da
API muda o que está salvo; a falta de rede nunca apaga o que a pessoa
digitou.

```mermaid
flowchart TD
  toque(["Toca Continuar"]) --> local{"Campos certos<br/>na tela?"}
  local -- "não" --> marca["Marca os campos errados"]
  local -- "sim" --> envia["PUT /v1/me/profile"]
  envia -- "200" --> guarda["Guarda a cópia do perfil"]
  guarda --> novo{"Primeiro cadastro?"}
  novo -- "sim" --> permissoes(["Passo 2: Permissões"])
  novo -- "não" --> perfil(["Volta ao Perfil"])
  envia -- "422 invalid_profile" --> marcaApi["Marca os campos<br/>com as mensagens da API"]
  envia -- "401" --> renova["Renova a sessão uma vez<br/>e repete (seção 3.4 da sessão)"]
  renova --> envia
  envia -- "sem resposta ou 5xx" --> espera["Fica na tela com os dados<br/>Sem internet agora..."]
  espera --> toque
```

## 3. Tabelas no PostgreSQL

```mermaid
erDiagram
  accounts ||--o| profiles : "tem um perfil depois do cadastro"
  accounts ||--o{ sessions : "um por aparelho"

  accounts {
    uuid id PK
    text phone "E.164, único, pode ser nulo"
    text email "minúsculas, único, pode ser nulo"
    boolean profile_complete
    timestamptz last_seen_at "novo: código confirmado ou renovação"
    timestamptz created_at
  }

  profiles {
    uuid account_id PK "FK accounts, ON DELETE CASCADE"
    text full_name "3 a 100, sai no certificado"
    text document_type "cpf ou passport"
    bytea document_encrypted "AES-256-GCM, nunca em texto"
    text document_masked "o que o painel vê"
    text emergency_name "2 a 60"
    text emergency_phone "celular em E.164"
    text travel_mode "walk ou bike"
    timestamptz created_at
    timestamptz updated_at
  }

  sessions {
    uuid id PK
    uuid account_id FK "ON DELETE CASCADE"
    text audience "app ou panel"
  }
```
