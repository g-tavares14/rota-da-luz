# Rota da Luz

Monorepo com três partes (detalhes no README.md de cada uma):

| Pasta     | O que é                                      |
| --------- | -------------------------------------------- |
| `app/`    | App do peregrino em Flutter (Android e iOS)  |
| `painel/` | Painel web da associação (React + TS + Vite) |
| `api/`    | API em Go com PostgreSQL/PostGIS             |

## Idioma

- Comentários, mensagens de log, mensagens de commit, PRs e textos de tela em
  português.
- Na `api/`, nomes no código (pacotes, tipos, funções, rotas, JSON, variáveis
  de ambiente) em inglês. No `app/` e no `painel/`, o código já usa nomes em
  português: siga o estilo do arquivo.

## Decisões

- As decisões aceitas do projeto estão em `docs/decisoes/` (índice no
  `README.md` da pasta). Leia as que valem para a parte que você vai mexer
  antes de começar.
- Decisão nova, ou mudança de uma aceita, entra no mesmo PR que a aplica:
  um arquivo novo a partir de `docs/decisoes/modelo.md` e a linha no índice.
  Nunca reescreva uma decisão aceita: crie uma nova que a substitui.
- PR que mexe em `docs/decisoes/` espera o Guilherme. Nunca ponha você mesmo
  o rótulo `decisao-aprovada`.
- O CI confere as decisões (`.github/workflows/decisoes.yml`). Se a revisão
  das decisões apontar uma violação, corrija o código ou, se o Guilherme
  decidiu outra coisa, registre a decisão nova. Falso positivo se resolve
  deixando a decisão mais clara, com o OK dele.

## Checagens

Antes de dar uma tarefa por terminada, rode as checagens da parte que mudou.
São as mesmas do CI (`.github/workflows/`):

| Parte            | Comandos (dentro da pasta)                                                                    |
| ---------------- | --------------------------------------------------------------------------------------------- |
| `api/`           | `gofmt -l .` (vazio), `golangci-lint run ./...`, `go test ./...`                              |
| `painel/`        | `npm run checar-formato`, `npm run tipos`, `npm run lint`, `npm test`                         |
| `app/`           | `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, `flutter test` |
| `docs/decisoes/` | `python3 .github/scripts/checar_registro.py` (na raiz)                                        |

O hook `Stop` em `.claude/settings.json` roda `.claude/hooks/checar.sh`, que
faz isso automaticamente nas partes alteradas da branch e devolve o erro se
algo falhar. Corrija a causa; não desligue regras nem o hook para passar. Se
uma regra der falso positivo, desligue só aquela regra na configuração do
linter (`api/.golangci.yml`, `painel/.oxlintrc.json`,
`app/analysis_options.yaml`) e explique o motivo ao usuário.

## SonarQube

- O projeto `g-tavares14_rota-da-luz` no SonarQube Cloud analisa cada PR
  (Automatic Analysis) e o quality gate é obrigatório para o merge na `main`.
- O MCP `sonarqube` (`.mcp.json`) está ligado a esse projeto:
  - Depois de editar arquivos Go, TS/TSX, Kotlin ou XML, analise-os com
    `analyze_code_snippet` passando `filePath` (o projeto está montado no
    container, não precisa mandar o conteúdo) e corrija o que aparecer. Dart
    não é suportado: no `app/`, vale o `flutter analyze`.
  - Depois de abrir ou atualizar um PR, consulte o quality gate e os issues
    novos do PR e corrija.
  - Só marque um issue como falso positivo ou aceito com o OK do usuário.
- Sem o MCP (Docker parado ou sem token), use o CLI:
  `sonar list issues --pull-request <n>` e `sonar qg status --pull-request <n>`.

## Git

- A `main` é protegida: toda mudança entra por PR, com CI e SonarQube verdes.
- Nunca commite `.env` nem tokens. O token do MCP fica no Chaveiro do macOS
  (veja `.claude/sonarqube-mcp.sh`).
