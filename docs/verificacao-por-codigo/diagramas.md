# Verificação por código: diagramas UML

Diagramas da [especificação](README.md), em Mermaid (o GitHub desenha na
própria página). Nomes de tipos e pacotes em português, como no app.

1. [Componentes do MVP local](#1-componentes-do-mvp-local)
2. [Sequência: pedir o código](#2-sequência-pedir-o-código)
3. [Sequência: confirmar o código](#3-sequência-confirmar-o-código)
4. [Estados da verificação](#4-estados-da-verificação)
5. [Classes da API em Go](#5-classes-da-api-em-go)
6. [Tabelas no PostgreSQL](#6-tabelas-no-postgresql)
7. [Comportamento da tela "Digite o código"](#7-comportamento-da-tela-digite-o-código)

## 1. Componentes do MVP local

Tudo roda na máquina de quem desenvolve. Nada sai para a internet.

```mermaid
flowchart LR
  subgraph celular["Emulador ou celular"]
    app["App Flutter<br/>Entrar → Digite o código"]
  end

  subgraph compose["docker compose"]
    api["API Go<br/>:8080"]
    pg[("PostgreSQL<br/>:5432")]
    mailpit["Mailpit<br/>SMTP :1025<br/>página :8025"]
  end

  log["Log da API<br/>(SMS falso)"]
  dev(["Quem desenvolve"])

  app -- "HTTP JSON" --> api
  api -- "pgx" --> pg
  api -- "SMTP (go-mail)" --> mailpit
  api -- "slog" --> log
  dev -. "lê o e-mail" .-> mailpit
  dev -. "lê o SMS" .-> log
```

Em produção, os e-mails usam SMTP com TLS. Os códigos por SMS do app e
do painel seguem este caminho, sem passar pelo console nem pelo Mailpit:

```mermaid
sequenceDiagram
  participant S as Serviço de verificação
  participant B as PostgreSQL
  participant E as SMSZenvia
  participant Z as Zenvia
  S->>B: Conferir limites e orçamento e criar verificação
  alt pedido permitido
    S->>E: Enviar código (até 10 s)
    E->>Z: POST /v2/channels/sms/messages
    alt 200 com a mensagem criada
      E-->>S: Aceite, sem comprovação de entrega
      S->>B: Marcar enviada
    else Recusa, falha ou resposta incerta
      E-->>S: Erro sem repetir o envio
      S->>B: Marcar falhou
    end
  else Limite ou orçamento esgotado
    B-->>S: Recusar sem enviar SMS
  end
```

## 2. Sequência: pedir o código

Vale para o primeiro envio e para o reenvio (o reenvio é o mesmo pedido).

```mermaid
sequenceDiagram
  autonumber
  actor P as Peregrino
  participant App as App (TelaEntrar)
  participant H as API: ManipuladorHTTP
  participant S as Servico
  participant R as Repositorio (PostgreSQL)
  participant E as Enviador (SMS ou e-mail)

  P->>App: digita o celular e toca "Receber código por SMS"
  App->>App: validação local (11 números, começa com 9)
  App->>H: POST /v1/verificacoes {canal, destino, finalidade}
  H->>S: PedirCodigo(ctx, pedido, ip)
  S->>S: NormalizarDestino() → +5512991234567

  alt destino inválido
    S-->>H: ErrDestinoInvalido
    H-->>App: 422 celular_invalido / ddd_invalido / email_invalido
    App-->>P: mensagem embaixo do campo
  else destino válido
    S->>R: ContarEnvios(destino, 1 h / 24 h) e ContarEnviosPorIP(ip, 1 h)
    R-->>S: contagens e último envio
    alt menos de 60 s desde o último
      S-->>H: ErrAguardeReenvio(reenviar_em)
      H-->>App: 429 aguarde_reenvio
    else passou do limite
      S-->>H: ErrLimiteDeEnvios(tentar_de_novo_em)
      H-->>App: 429 limite_de_envios
    else pode enviar
      S->>S: GerarCodigo() 6 números (crypto/rand)
      S->>S: hash = HMAC-SHA256(chave, id:codigo)
      S->>R: Criar(verificacao)
      Note over R: estado = enviando<br/>expira_em = now() + 10 min
      S->>E: Enviar(ctx 10 s, destino, texto com o código)
      alt enviou
        E-->>S: ok
        S->>R: MarcarEnviada(id) e SubstituirAnteriores(destino)
        S-->>H: Verificacao
        H-->>App: 201 {id, destino_mascarado, expira_em, reenviar_em}
        App-->>P: abre "Digite o código"
      else falhou
        E-->>S: erro
        S->>R: MarcarFalha(id)
        S-->>H: ErrFalhaNoEnvio
        H-->>App: 503 falha_no_envio
        App-->>P: "Tente de novo ou use o e-mail."
      end
    end
  end
```

## 3. Sequência: confirmar o código

```mermaid
sequenceDiagram
  autonumber
  actor P as Peregrino
  participant App as App (TelaCodigo)
  participant H as API: ManipuladorHTTP
  participant S as Servico
  participant R as Repositorio (PostgreSQL)
  participant C as Contas

  P->>App: digita 6 números e toca "Confirmar"
  App->>App: validação local (6 números)
  App->>H: POST /v1/verificacoes/{id}/confirmacao {codigo}
  H->>S: ConfirmarCodigo(ctx, id, codigo)
  S->>R: BEGIN e BuscarParaConfirmar(id) com FOR UPDATE
  R-->>S: verificacao

  alt não existe
    S-->>H: ErrNaoEncontrada
    H-->>App: 404
  else estado ≠ enviada (usada, substituída, bloqueada)
    S->>R: ROLLBACK
    S-->>H: ErrCodigoUsado / Substituido / Bloqueado
    H-->>App: 410 com o motivo
  else expira_em ≤ now()
    S->>R: ROLLBACK
    S-->>H: ErrCodigoExpirado
    H-->>App: 410 codigo_expirado
    App-->>P: limpa as caixas e libera "Reenviar código"
  else dentro do prazo
    S->>S: tentativas + 1 e hmac.Equal(hash, HMAC(chave, id:codigo))
    alt código certo
      S->>R: MarcarConfirmada(id, tentativas)
      S->>C: EncontrarOuCriar(destino)
      C-->>S: conta {cadastro_completo}
      S->>R: COMMIT
      S-->>H: resultado + sessão
      H-->>App: 200 {sessão, cadastro_completo}
      alt cadastro_completo
        App-->>P: vai para o Caminho
      else conta nova ou incompleta
        App-->>P: vai para o Cadastro, passo 1
      end
    else código errado e tentativas < 5
      S->>R: SalvarTentativa(id, tentativas) e COMMIT
      S-->>H: ErrCodigoIncorreto(restantes)
      H-->>App: 422 codigo_incorreto {tentativas_restantes}
      App-->>P: "Código errado. Você ainda tem N tentativas."
    else código errado na 5ª tentativa
      S->>R: MarcarBloqueada(id) e COMMIT
      S-->>H: ErrCodigoBloqueado
      H-->>App: 410 codigo_bloqueado
      App-->>P: "Você errou 5 vezes. Peça um novo código."
    end
  end
```

## 4. Estados da verificação

`expirada` não é gravada no banco: é `enviada` com `expira_em` no passado. O
diagrama mostra como estado porque é assim que a pessoa enxerga.

```mermaid
stateDiagram-v2
  direction LR
  [*] --> enviando: POST /v1/verificacoes<br/>(destino válido, dentro do limite)

  enviando --> enviada: provedor aceitou
  enviando --> falhou: provedor recusou<br/>ou passou de 10 s

  enviada --> enviada: código errado<br/>[tentativas < 5]
  enviada --> confirmada: código certo<br/>[antes de 10 min]
  enviada --> bloqueada: 5ª tentativa errada
  enviada --> expirada: passaram 10 min
  enviada --> substituida: novo pedido para<br/>o mesmo destino

  confirmada --> [*]
  falhou --> [*]
  bloqueada --> [*]
  expirada --> [*]
  substituida --> [*]

  note right of enviada
    Só neste estado um código é aceito.
    Uma verificação "enviada" por destino
    e finalidade, no máximo.
  end note
```

Depois de 24 horas, qualquer estado final é apagado pela limpeza diária.

## 5. Classes da API em Go

Camadas: `http` só traduz JSON e códigos HTTP; `verificacao` tem as regras;
`postgres`, `email` e `sms` são as pontas trocáveis. As interfaces ficam no
pacote que as usa (`verificacao`), e as implementações nos pacotes de fora.

```mermaid
classDiagram
  direction TB

  namespace verificacao {
    class Servico {
      -repo Repositorio
      -sms EnviadorDeSMS
      -email EnviadorDeEmail
      -gerador GeradorDeCodigo
      -hasher HasherDeCodigo
      -contas Contas
      -limites Limites
      +PedirCodigo(ctx, Pedido, ip) Verificacao, error
      +ConfirmarCodigo(ctx, id, codigo) Resultado, error
    }
    class Pedido {
      +Canal Canal
      +Destino string
      +Finalidade Finalidade
    }
    class Destino {
      +Canal Canal
      +Valor string
      +NormalizarCelular(texto) Destino, error
      +NormalizarEmail(texto) Destino, error
      +Mascarado() string
    }
    class Verificacao {
      +ID uuid
      +Canal Canal
      +Destino string
      +Finalidade Finalidade
      +CodigoHash []byte
      +Estado Estado
      +Tentativas int
      +CriadaEm time
      +ExpiraEm time
      +PodeConfirmar(agora) error
      +RegistrarTentativa(certo bool) error
    }
    class Limites {
      +Validade = 10 min
      +MaxTentativas = 5
      +EsperaReenvio = 60 s
      +PorDestinoHora = 5
      +PorDestinoDia = 10
      +PorIPHora = 20
    }
    class Canal {
      <<enumeration>>
      sms
      email
    }
    class Finalidade {
      <<enumeration>>
      entrar_app
      entrar_painel
    }
    class Estado {
      <<enumeration>>
      enviando
      enviada
      falhou
      confirmada
      bloqueada
      substituida
    }
    class Repositorio {
      <<interface>>
      +Criar(ctx, Verificacao) error
      +SubstituirAnteriores(ctx, destino, finalidade) error
      +ContarEnvios(ctx, destino, desde) int
      +ContarEnviosPorIP(ctx, ip, desde) int
      +BuscarParaConfirmar(ctx, tx, id) Verificacao
      +Salvar(ctx, tx, Verificacao) error
    }
    class EnviadorDeSMS {
      <<interface>>
      +Enviar(ctx, para, texto) error
    }
    class EnviadorDeEmail {
      <<interface>>
      +Enviar(ctx, Mensagem) error
    }
    class GeradorDeCodigo {
      <<interface>>
      +Gerar() string
    }
    class HasherDeCodigo {
      <<interface>>
      +Hash(id, codigo) []byte
      +Conferir(hash, id, codigo) bool
    }
    class Contas {
      <<interface>>
      +EncontrarOuCriar(ctx, tx, Destino) Conta
    }
  }

  class ManipuladorHTTP {
    -servico Servico
    +PostVerificacoes(w, r)
    +PostConfirmacao(w, r)
  }
  class RepositorioPostgres {
    -pool pgxpool.Pool
  }
  class SMSConsole {
    -log slog.Logger
  }
  class SMSZenvia {
    -token string
    -remetente string
  }
  class SMSTwilio {
    -conta string
    -token string
  }
  class EmailSMTP {
    -cliente gomail.Client
    -remetente string
  }
  class GeradorCryptoRand
  class HasherHMAC {
    -chave []byte
  }

  ManipuladorHTTP --> Servico
  Servico --> Repositorio
  Servico --> EnviadorDeSMS
  Servico --> EnviadorDeEmail
  Servico --> GeradorDeCodigo
  Servico --> HasherDeCodigo
  Servico --> Contas
  Servico ..> Pedido
  Servico ..> Destino
  Servico ..> Verificacao
  Servico ..> Limites
  Verificacao --> Canal
  Verificacao --> Finalidade
  Verificacao --> Estado

  RepositorioPostgres ..|> Repositorio
  SMSConsole ..|> EnviadorDeSMS
  SMSZenvia ..|> EnviadorDeSMS
  SMSTwilio ..|> EnviadorDeSMS
  EmailSMTP ..|> EnviadorDeEmail
  GeradorCryptoRand ..|> GeradorDeCodigo
  HasherHMAC ..|> HasherDeCodigo
```

`SMSTwilio` é só uma alternativa, não há troca automática. Nos testes, o
`GeradorDeCodigo` devolve um código fixo e os enviadores guardam as mensagens
na memória, assim dá para testar o serviço inteiro sem rede nem relógio real.

## 6. Tabelas no PostgreSQL

```mermaid
erDiagram
  CONTAS ||--o{ VERIFICACOES : "confirmou"

  VERIFICACOES {
    uuid id PK
    text canal "sms | email"
    text destino "E.164 ou e-mail em minúsculas"
    text finalidade "entrar_app | entrar_painel"
    bytea codigo_hash "HMAC-SHA256, 32 bytes"
    text estado "enviando | enviada | falhou | confirmada | bloqueada | substituida"
    smallint tentativas "0 a 5"
    inet ip "quem pediu"
    timestamptz criada_em "default now()"
    timestamptz expira_em "criada_em + 10 min"
    timestamptz confirmada_em "nulo até confirmar"
    uuid conta_id FK "nulo até confirmar"
  }

  CONTAS {
    uuid id PK
    text celular UK "E.164, pode ser nulo"
    text email UK "minúsculas, pode ser nulo"
    boolean cadastro_completo
    timestamptz criada_em
  }
```

Índices e regras:

- `(destino, criada_em DESC)`: limites por destino e busca da verificação
  ativa.
- `(ip, criada_em DESC)`: limite por IP.
- Índice único parcial `(destino, finalidade) WHERE estado = 'enviada'`:
  garante no banco que só existe um código valendo por destino.
- `CHECK (tentativas BETWEEN 0 AND 5)` e `CHECK (estado IN (...))`.
- `CONTAS` aparece só com os campos que a verificação usa; o resto do cadastro
  fica na especificação do cadastro. A
  [especificação da sessão](../sessao/diagramas.md#6-tabelas-no-postgresql)
  troca `conta_id` por `panel_user_id` (a verificação do painel aponta para
  quem digitou a senha) e liga as contas às sessões, não às verificações.

## 7. Comportamento da tela "Digite o código"

Como a tela que já existe (`TelaCodigo`) reage às respostas da API.

```mermaid
flowchart TD
  inicio(["Abre a tela<br/>destino mascarado + relógio de reenvio"]) --> digitando

  digitando["Digitando<br/>caixa da vez em amarelo"] -- "Confirmar com menos de 6" --> erroLocal["Faltam números: o código tem 6."]
  erroLocal --> digitando
  digitando -- "Confirmar com 6" --> enviando["Conferindo...<br/>botão desabilitado"]

  enviando -- "200 e cadastro completo" --> caminho(["Caminho"])
  enviando -- "200 e cadastro incompleto" --> cadastro(["Cadastro, passo 1"])
  enviando -- "422 codigo_incorreto" --> errado["Código errado.<br/>Você ainda tem N tentativas.<br/>anel laranja"]
  errado --> digitando
  enviando -- "410 expirado ou bloqueado" --> novo["Mensagem + caixas limpas<br/>Reenviar liberado na hora"]
  enviando -- "sem internet" --> semRede["Sem internet. Este passo precisa de sinal."]
  semRede --> digitando

  digitando -- "relógio chega a 0:00" --> podeReenviar["Link Reenviar código"]
  novo --> podeReenviar
  podeReenviar -- "toca" --> pedir["POST /v1/verificacoes<br/>(mesmo destino)"]
  pedir -- "201" --> digitando
  pedir -- "429" --> espera["Espere ou tente mais tarde"]
  espera --> digitando

  digitando -- "Trocar número" --> entrar(["Volta para Entrar"])
```
