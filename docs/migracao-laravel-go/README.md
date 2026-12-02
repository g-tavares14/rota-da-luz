# Plano: migrar a API da fase 1 para o Laravel Go

- **Data:** 2026-12-02
- **Vale para:** api/
- **Estado:** plano para discussão; nada foi implementado
- **Decisão ligada:** [0026](../decisoes/0026-laravel-go-na-api.md) (proposta)

## 1. Resumo

O Laravel Go existe e é oficial: foi anunciado hoje (2026-12-02) no blog do
Laravel, por Taylor Otwell, como **primeiro beta**
([post](https://laravel.com/blog/introducing-laravel-for-go),
[documentação](https://laravel.com/go/docs)). Roda sobre o `net/http` da
biblioteca padrão e pede Go 1.27, o mesmo da `api/`.

**Recomendação: não migrar a fase 1 agora.** Reavaliar quando sair a 1.0 ou
quando uma fase precisar do que ele traz pronto (fila de jobs, agendador,
login do painel com cookie). Até lá, no máximo um experimento curto, numa
branch que não entra na `main` (seção 6, passo 1).

Os motivos, em uma linha cada:

1. É um beta de um dia, versão 0.x, com aviso de que pode quebrar a API
   antes da 1.0, e o piloto é em 2027.
2. Quase nada do que a fase 1 tem de difícil vem pronto: token de acesso e
   renovação com detecção de reuso, código com HMAC, limites no relógio do
   banco, SMTP para o Mailpit e SMS da Zenvia continuam escritos por nós.
3. A parte que ele substituiria é a cola HTTP, por volta de 20% das ~4.600
   linhas de produção. As regras e o SQL ficam iguais.
4. O que ganharíamos (fila, agendador, rastreamento, cookie do painel) só
   faz falta da fase 3 em diante.

## 2. O que o Laravel Go oferece (conferido na documentação)

| Assunto     | O que tem                                                                                                       | Serve à fase 1?                                                                                          |
| ----------- | --------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| Rotas       | `routes/api.go`, grupos, middleware; o app é um `http.Handler` e aceita handlers do `net/http` (`route.Handle`) | sim, e permite migrar aos poucos                                                                         |
| Validação   | structs com `Rules`, 422 automático                                                                             | em parte: o formato do 422 é dele; o nosso (`invalid_profile` + `fields`) precisa ser mantido à mão      |
| Banco       | builder de consultas, modelos, `db.Transaction(ctx, ...)`, SQL cru (`db.Raw`, `db.Exec`)                        | em parte: o driver por baixo (pgx ou `database/sql`) e usar o nosso pool **não estão documentados**      |
| Migrações   | funções Go em `database/migrations/`, só para a frente, schema builder com `Geometry`/`Geography`               | sim, mas troca o goose; não há tipo Go documentado para PostGIS                                          |
| Autenticação | sessão por cookie, bcrypt; token de API só escrevendo um "request guard" próprio                               | não: tokens opacos, renovação e reuso (0012, 0013, 0020) continuam nossos                                |
| Senhas      | bcrypt                                                                                                          | conflita com o Argon2id da decisão 0014 (painel)                                                         |
| Limites     | `rate` e `middleware.Throttle*`, balde de fichas em cache (memória, banco ou Redis)                             | não: os limites da 0022/0023 são janelas exatas no PostgreSQL, com trava e relógio do banco (0015)       |
| E-mail      | Resend, SES, `log`, failover; **sem SMTP**                                                                      | só com um transporte próprio sobre o go-mail (Mailpit)                                                   |
| SMS         | Telnyx e `log`; outro provedor não está documentado                                                             | não: a decisão 0011 prevê Zenvia; mantemos a nossa interface `SMSSender`                                 |
| Agendador   | `schedule:run` por cron, `OnOneRunner` com cache compartilhado                                                  | substituiria a limpeza horária com trava consultiva                                                       |
| Testes      | `tests.New` com PostgreSQL real em bancos copiados, transação por teste, relógio controlável                  | sim, mas muda o jeito dos testes do banco (`TEST_DATABASE_URL`) e o usuário precisa de `CREATEDB`        |
| Outros      | filas, workflows, WebSockets, OpenTelemetry, Inertia, feature flags, CLI e Laravel Cloud                       | não na fase 1                                                                                            |

Pontos que a documentação não responde e que só o código do módulo
(`go.laravel.com/...`) responde: o driver do banco e se dá para entregar o
nosso `pgxpool`; se `SELECT ... FOR UPDATE`, `clock_timestamp()` e
`pg_try_advisory_lock` funcionam dentro do `db.Transaction` sem surpresa;
como escrever um enviador de SMS próprio; e o que o rastreamento automático
grava (IP inteiro e cabeçalhos seriam um problema para a decisão 0016). Não
achei o repositório público no GitHub em nenhuma página.

## 3. O que existe na fase 1

Fase 1 fechada: F1.1 a F1.5 na API (issues #23 a #27), mais as correções de
segurança dos PRs #99 a #111 e a escala do PR #112.

| Pacote                  | Linhas (produção / teste) | O que faz                                                          |
| ----------------------- | ------------------------- | ------------------------------------------------------------------ |
| `cmd/api`               | 199 / 421                 | monta tudo, migra, limpeza horária, alerta de conversão de SMS     |
| `internal/config`       | 285 / 286                 | variáveis de ambiente e recusas de produção                        |
| `internal/httpapi`      | 1.064 / 1.733             | rotas, middleware do token, IP real, limite em andamento, log      |
| `internal/verification` | 955 / 1.127               | destino, sorteio, HMAC, limites, orçamento de SMS, confirmação     |
| `internal/session`      | 445 / 440                 | tokens opacos, prazos, renovação, reuso, saída                     |
| `internal/profile`      | 444 / 511                 | cadastro, CPF cifrado com AES-256-GCM e mascarado                  |
| `internal/postgres`     | 1.057 / 2.076             | pool pgx, goose, SQL com `FOR UPDATE`, travas e limpeza            |
| `internal/email`, `sms` | 167 / 376                 | go-mail por SMTP; SMS falso no log e no Mailpit                    |
| `migrations/`           | 8 arquivos SQL            | verificações, contas, sessões, perfis, índices                     |

As decisões que valem para a `api/` e que qualquer migração tem de manter:
0002 (stack), 0004 (idioma), 0005 (especificação antes), 0011 (envio dos
códigos), 0012 (tokens opacos), 0013 e 0020 (sessão sem internet e reuso),
0014 (login do painel, ainda não feito), 0015 (relógio e travas no banco),
0016 (LGPD e log), 0018 (qualidade no CI), 0021 (CPF), 0022 (orçamento de
SMS), 0023 (limites dos códigos), 0024 (escala, proposta) e 0025 (cobertura
de 80%).

## 4. O que se ganha e o que se perde

**Ganha:**

- Agendador com uma instância só (`OnOneRunner`) no lugar do laço com trava
  consultiva em `cmd/api`.
- Filas e workflows prontos para a fase 3 (posição e carimbos em lote) e
  para o envio de SMS fora do pedido HTTP.
- OpenTelemetry automático em HTTP, banco e jobs.
- Para o login do painel (0014): sessão em cookie, CSRF e cookies cifrados já
  prontos no grupo `web`.
- Testes de ponta a ponta com relógio controlável e asserções no banco.
- Um caminho de hospedagem (Laravel Cloud, com Postgres gerenciado; PostGIS
  lá não está confirmado).

**Perde ou paga:**

- Estabilidade: 0.x, mudanças que quebram antes da 1.0, sem repositório
  público achado e sem histórico de segurança.
- Controle: prazos do servidor (hoje 15/20/60 s, o dele é 30 s com 503),
  limite de pedidos em andamento com `Retry-After` (0024), formato dos erros
  e linha de log por pedido viram configuração de terceiro a conferir.
- A 0002 ("só a biblioteca padrão e poucas dependências") deixa de valer e
  precisa ser substituída.
- Testes: ~7.000 linhas escritas com falsos e `TEST_DATABASE_URL` precisam
  ser adaptadas sem cair abaixo dos 80% (0025).
- Tempo: o plano da seção 6 são cerca de 10 PRs que não entregam nada novo
  para o peregrino, enquanto a fase 2 espera a F0.2.

## 5. Riscos

| Risco                                                                     | Como tratar                                                                       |
| ------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| Beta muda a API no meio da migração                                       | versão fixa no `go.mod`; não começar antes da 1.0                                 |
| O driver não deixa `FOR UPDATE`/`clock_timestamp()` como hoje (0015)      | experimento do passo 1 prova antes de qualquer PR na `main`                       |
| Contrato HTTP muda sem querer (códigos de erro, mensagens, cabeçalhos)    | os testes de `httpapi` viram testes de contrato e rodam contra as duas montagens  |
| Rastreamento ou log do framework grava IP, token ou destino (0012, 0016)  | conferir no experimento; desligar o que gravar dado pessoal                       |
| Rate limit em cache de memória em várias instâncias                       | não usar o `rate` para os limites dos códigos; ficam no PostgreSQL                |
| Bancos de teste copiados exigem `CREATEDB` no CI                          | ajustar o serviço do PostgreSQL no `api.yml` no mesmo PR                          |
| PostGIS sem tipo Go (fase 2)                                              | tipo próprio com `driver.Valuer`/`sql.Scanner` ou SQL cru com `ST_*`              |

Um ponto a favor de migrar cedo, se um dia for migrar: ainda não há
produção nem dado real, então trocar o goose pelas migrações dele é só
recriar o banco. Depois da fase 8 isso vira uma migração de dados.

## 6. Passos, se a decisão for migrar

Cada passo é uma branch e um PR, com commits atômicos, CI e SonarQube
verdes. Passos que mexem em `docs/decisoes/` esperam a revisão do
Guilherme. O contrato HTTP de `api/README.md` não muda em nenhum passo.

1. **Experimento (1 a 2 dias, branch descartável, não entra na `main`).**
   Um app `laravel new --go` mínimo que responde estas perguntas: qual é o
   driver e se aceita o nosso `pgxpool`; `FOR UPDATE`, `clock_timestamp()` e
   trava consultiva dentro do `db.Transaction`; montar o `httpapi.NewRouter`
   atual com `route.Handle` e os testes de `httpapi` passando por ele;
   transporte de e-mail sobre o go-mail chegando no Mailpit; o que o
   rastreamento grava; `tests.New` no PostgreSQL do CI com cobertura. Sai um
   relatório curto em `docs/migracao-laravel-go/`.
2. **Decisão e especificação.** A 0026 passa a aceita (ou abandonada) e uma
   decisão nova substitui a 0002 na parte da API. Esta pasta ganha o
   mapeamento final pacote por pacote e o diagrama de como fica a `api/`.
3. **Casca sem mudança de comportamento.** O `main.go` passa a subir o
   Laravel Go, que monta o roteador atual inteiro com `route.Handle`. Mesmo
   binário, mesmas rotas, mesmos testes.
4. **Configuração e serviços.** `internal/config` e a montagem de
   `cmd/api` vão para `bootstrap/app.go` e `services/services.go`; as
   recusas de produção (SMS falso, `CODE_SECRET`, `CPF_KEY`, TLS) ficam.
5. **Migrações.** Os 8 arquivos SQL viram migrações dele com o mesmo SQL em
   `db.Exec`; o goose sai. Sem produção, o banco de desenvolvimento é
   recriado.
6. **Tarefas de hora em hora.** Limpeza da LGPD e alerta de conversão de SMS
   vão para o agendador com `OnOneRunner`, com cache no banco.
7. **Rotas, da menos para a mais sensível**, uma por PR: `/health`;
   `GET /v1/me` com um guard que chama o `session.Service`; `PUT
   /v1/me/profile` mantendo o 422 `invalid_profile`; `POST
   /v1/sessions/refresh` e `DELETE /v1/sessions/current`; por último
   `POST /v1/verifications` e a confirmação. Os pacotes `verification`,
   `session`, `profile` e o SQL de `postgres` não mudam nesses passos.
8. **E-mail e SMS.** Transporte próprio sobre o go-mail registrado como
   mailer; o SMS continua atrás da nossa interface `SMSSender` (Zenvia na
   fase 8).
9. **Limpeza.** Sai o que sobrou de `httpapi` (servidor, limite em
   andamento, log por pedido) que o framework cobre de forma equivalente,
   sempre com teste mostrando o mesmo comportamento; `api/README.md` e
   `CLAUDE.md` atualizados.

## 7. Quando reavaliar

- Saiu a 1.0 do Laravel Go, com promessa de compatibilidade.
- A fase 3 vai começar e precisa de fila de jobs para os lotes da decisão
  0024.
- O login do painel (0014) vai ser implementado e o cookie com CSRF pronto
  pesa a favor.

Nesses momentos, começar pelo passo 1 com a versão da época.
