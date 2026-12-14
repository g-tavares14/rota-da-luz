# Antes de levar a Rota da Luz a campo

## O que falta comprovar

- **SMS (#79).** Confirmar o custo com a faculdade e o
  [orçamento](decisoes/0022-orcamento-de-sms.md) com a associação. Depois
  da autorização, configurar a [Zenvia](../api/README.md#sms-de-verificação)
  e confirmar que um telefone de teste recebe o código e consegue entrar.
  O aceite do provedor e o teste simulado não comprovam entrega. Não
  registrar código, número nem credenciais. Não expor o ambiente de
  desenvolvimento.
- **Hospedagem (#80).** Definir com a faculdade onde rodar a API e o
  PostgreSQL/PostGIS. Em produção, conferir TLS, segredos, origem do painel e
  proxies conforme o [guia da API](../api/README.md). Testar de fora da rede
  com certificado válido: `GET /health` precisa devolver 200 com `status` e
  `database` iguais a `ok`. Isso não testa o SMS, o mapa nem o backup.
  Restaurar um backup automático em instância isolada e registrar data da
  cópia, tempo de recuperação e resultado. Guardar a `CPF_KEY` separadamente
  e confirmar que é recuperável, sem anexá-la ao relato.
- **Campo (#82).** Depois de #79 e #80, baixar o pacote com o mapa e seguir o
  [ensaio de campo](app-offline/README.md#ensaio-de-campo) numa etapa curta.
  Distinguir os [dados provisórios](decisoes/0027-rota-provisoria.md) dos
  oficiais. Registrar versão, aparelho, passos, resultado esperado e observado
  sem dados pessoais. Conferir as [pendências de SOS](sos/README.md) sem
  acionar serviços de emergência.
- **Distribuição (#84).** Resolver os problemas críticos de campo (#83).
  Conferir [privacidade e termos](decisoes/0016-dados-pessoais-lgpd.md) com
  a associação (#81). Usar `API_URL` HTTPS, trocar a
  [assinatura de depuração](../app/android/app/build.gradle.kts) pela de
  distribuição e configurar a equipe iOS. Confirmar a instalação nos aparelhos
  do grupo pelo TestFlight e pelo teste interno do Google Play.

## Ensaiar a distribuição sem assinar (#84)

No Linux ou macOS com Python 3.10+ e o Flutter do CI, rode na pasta `app/`:

```sh
flutter pub get --enforce-lockfile
python3 -B -m unittest discover -s tool -p test_conferir_distribuicao.py
python3 tool/conferir_distribuicao.py
```

O último comando verifica as declarações Android e iOS na origem (permissões,
rede e exclusões de backup do Android). Em uma pasta temporária e com as
dependências em cache, compila o Dart de `lib/main.dart` em modo release para
Android ARM64 e confere o formato e o endereço reservado `https://api.invalid`
no resultado. Não usa o servidor real. Para conferir só os manifestos, sem o
Flutter, passe `--so-manifestos`.

Isso **não gera um instalador** e não cobre a integração dos plugins nativos,
o manifesto final, a aceitação das permissões ou a assinatura. Ainda se deve
configurar a chave de distribuição no lugar da chave de depuração Android e
a equipe iOS no Xcode, compilar com a URL HTTPS do piloto, conferir os artefatos
assinados e repetir a ficha de aceite nos aparelhos do grupo. Não distribua a
compilação de ensaio nem use credenciais no endereço da API.

## Conferir o pacote antes de sair (#40, #44 e #82)

No computador, use o mesmo endereço da API de teste que vai no app. A
[API local](../api/README.md) precisa da rota importada e do
[mapa](../api/data/mapa/README.md) em `ROUTE_TILES_FILE`. Fora de localhost,
use HTTPS. Não passe credenciais.

```sh
cd app
flutter pub get --enforce-lockfile
flutter test test/conferir_campo.dart --dart-define=API_URL=http://127.0.0.1:8080
```

Por padrão, dados provisórios na rota, nos carimbos ou nos apoios reprovam
a checagem. **Só para ensaio**, acrescente `--dart-define=ENSAIO_PROVISORIO=true`
ao último comando. Isso não altera o app nem autoriza o uso em produção.

O teste usa apenas os dois GET públicos do pacote e do mapa. Interrompe o
download, exige retomada com `206` pelo servidor ou proxy e usa o próprio
app para validar o tamanho e o SHA-256. Depois reabre o SQLite e decodifica
tiles locais do início, meio e fim da lista de pontos no zoom inicial (14).
Anote a versão e o identificador do mapa exibidos; a pasta de teste é apagada.
A amostra não garante a cobertura de toda a rota nem substitui a
[ficha de GPS e bateria em Android e iOS](app-offline/README.md#ensaio-de-campo).

## Conferir a recuperação da API (#80)

Antes de contratar a hospedagem, rode o ensaio como usuário comum no Linux
ou macOS, com Python 3.10+, Go na versão do projeto, OpenSSL com `-addext` e
binários do PostgreSQL 17 com PostGIS no `PATH`:

```sh
cd api
python3 scripts/rehearse_health.py
```

O comando usa um diretório temporário e portas livres em `127.0.0.1`. Compila
`cmd/api` com uma única troca via `go build -overlay`: limitar o endereço
HTTP ao computador local. Não altera o código do projeto. Roda em
`APP_ENV=production` com segredos descartáveis, sem ler o `.env`, e chama só
`GET /health`. Não envia SMS ou e-mail. O banco é novo, sem dados reais.
O administrador do ensaio instala o PostGIS; a API aplica as migrações com
uma conta sem privilégios de superusuário.

Espere **200 → 503 → 200** ao parar e reativar o banco, depois **200** ao
reiniciar a API com `SIGTERM`. O ensaio confere também o JSON das respostas,
a conexão da API ao PostgreSQL com TLS (`verify-full`) e todas as versões
das migrações no banco. Uma falha encerra o comando com erro. Isto não
valida DNS, HTTPS público, proxy, segredos ou backup do provedor. Ainda é
preciso conferir a hospedagem de fora da rede.

## Ensaio local de restauração

Em `api/`, com Bash, Go, OpenSSL e binários do PostgreSQL 17 com PostGIS
no `PATH`, rode como usuário comum. O ensaio cria um servidor temporário em
`127.0.0.1:55577` com senha aleatória, aplica as migrações com a rota provisória
e restaura o backup em outro banco vazio. Não usa o Compose nem a
`DATABASE_URL` do projeto.

```bash
(
  set -eu
  umask 077
  unset PGHOSTADDR PGSERVICE PGOPTIONS PGDATABASE
  lab=$(mktemp -d /tmp/rota.XXXXXXXX)
  export PGHOST=127.0.0.1 PGPORT=55577 PGUSER="$(id -un)" PGSSLMODE=disable
  limpar() {
    if [ -f "$lab/db/postmaster.pid" ]; then
      pg_ctl -D "$lab/db" -m fast -w stop || exit 1
    fi
    rm -rf -- "$lab"
  }
  trap limpar EXIT
  PGPASSWORD=$(openssl rand -hex 24)
  export PGPASSWORD
  printf '%s\n' "$PGPASSWORD" > "$lab/senha"
  initdb -D "$lab/db" --locale=C --encoding=UTF8 --pwfile="$lab/senha" \
    --auth-local=peer --auth-host=scram-sha-256
  pg_ctl -D "$lab/db" -l "$lab/log" -o "-k '' -h $PGHOST -p $PGPORT" -w start || {
    cat "$lab/log" >&2
    exit 1
  }
  createdb origem
  createdb destino
  DATABASE_URL="host=$PGHOST port=$PGPORT dbname=origem sslmode=disable" \
    go run ./cmd/import-route -manifest data/rota-provisoria/rota.json
  pg_dump -Fc -f "$lab/rota.dump" origem
  pg_restore --single-transaction -d destino "$lab/rota.dump"
  for banco in origem destino; do
    for tabela in routes stages stamp_points pois; do
      psql -XqAt -v ON_ERROR_STOP=1 -d "$banco" \
        -c "SELECT row_to_json(t)::text FROM $tabela t ORDER BY 1" > "$lab/$banco.$tabela"
      test -s "$lab/$banco.$tabela"
    done
  done
  for tabela in routes stages stamp_points pois; do
    cmp "$lab/origem.$tabela" "$lab/destino.$tabela"
    echo "$tabela: conteúdo idêntico"
  done
)
```

O resultado esperado são quatro tabelas com conteúdo idêntico, inclusive as
geometrias. O ensaio não valida o agendamento do provedor, as permissões de
produção nem a recuperação dos segredos.
