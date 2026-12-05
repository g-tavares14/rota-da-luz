# Mapa offline

Como a API entrega ao app o mapa do caminho para usar sem internet: tiles
vetoriais só do corredor da rota, num arquivo PMTiles que o app baixa
inteiro. É o F2.6. O pacote offline ([F2.4 e F2.5](../pacote-offline/README.md))
diz qual arquivo é o atual; a linha da rota, os pontos e os apoios continuam
vindo do pacote e são desenhados pelo app por cima do mapa.

Segue as decisões [0002](../decisoes/0002-stack-do-app-e-da-api.md) (mapa
offline em PMTiles), [0007](../decisoes/0007-offline-primeiro.md) (o app
funciona sem internet) e [0027](../decisoes/0027-rota-provisoria.md) (rota
provisória até os dados oficiais). Os diagramas estão em
[diagramas.md](diagramas.md).

## Resumo das decisões

| Assunto   | Decisão                                                                                            |
| --------- | -------------------------------------------------------------------------------------------------- |
| Formato   | PMTiles v3 com tiles vetoriais (MVT), um arquivo só. Não MBTiles (seção 2.1).                      |
| Área      | Corredor de 2 km de cada lado da linha com tudo (zoom 12 a 15); 15 km só com o principal (8 a 11). |
| Dados     | Overture Maps (vias, água, uso do solo, prédios e nomes de lugar), que vem do OpenStreetMap.       |
| Geração   | Script `api/data/mapa/gerar_tiles.py` + tippecanoe. Mesmos dados de entrada, mesmo arquivo.        |
| Tamanho   | 9,7 MB com a rota provisória; a meta do issue é menos de 100 MB.                                   |
| Onde fica | Fora do git. A API lê o arquivo do caminho em `ROUTE_TILES_FILE`.                                  |
| Endereço  | `GET /v1/route/map`, público, com `ETag`, `Range` e prazo longo para redes lentas.                 |
| No pacote | Campo `map` com endereço, tamanho e SHA-256 do arquivo; `format` 3.                                |

## 1. O que o mapa precisa mostrar

Na caminhada, o peregrino usa o mapa para se orientar: que rua pegar na
bifurcação, de que lado está o rio, onde fica o centro da cidade. Não precisa
de mapa do estado inteiro nem de zoom de satélite. O que importa:

- As vias por onde se anda, das rodovias às trilhas e escadarias.
- Rios, represas e córregos (a represa de Paraibuna é referência).
- Prédios e uso do solo (praça, cemitério, escola, igreja) nas cidades.
- Nomes de cidades e bairros.

A linha da rota, os pontos de carimbo e os apoios não estão no mapa: o app
desenha por cima, a partir do pacote, e eles mudam sem precisar refazer o
mapa.

## 2. O arquivo

### 2.1 Formato

[PMTiles v3](https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md)
com tiles vetoriais Mapbox Vector Tile (MVT), comprimidos com gzip dentro do
arquivo. Zoom 8 a 15; o app amplia o 15 para ver mais perto.

- **PMTiles e não MBTiles:** o issue #38 falava em MBTiles, mas a decisão
  0002 já escolheu PMTiles. É um arquivo só, sem SQLite, que a API serve
  como arquivo comum e que o app lê direto com `flutter_map` +
  `vector_map_tiles` + `vector_map_tiles_pmtiles` (fase 3). O conteúdo dos
  tiles é o mesmo nos dois formatos.
- **Vetorial e não imagem:** o mesmo arquivo serve o tema Sol e o Noite
  (decisão 0008), o texto fica nítido em qualquer tela e o arquivo fica
  muito menor que imagens do mesmo corredor.

### 2.2 Área

- **Corredor:** 2 km de cada lado da linha da rota (_buffer_ na projeção
  SIRGAS 2000 / UTM 23S). Do zoom 12 ao 15, tudo o que está no corredor
  entra, recortado na borda. Quem sai da rota (o aviso dispara a 300 m na
  rota provisória) ainda vê o mapa em volta.
- **Contexto:** 15 km de cada lado. Do zoom 8 ao 11, só rodovias e estradas
  principais, rios e represas grandes e os nomes das cidades, para o
  peregrino saber onde está na região.

### 2.3 Camadas

Todas as feições têm `mz`, o zoom a partir do qual aparecem.

| Camada      | Geometria    | Atributos                                         | Zoom                                                                 |
| ----------- | ------------ | ------------------------------------------------- | -------------------------------------------------------------------- |
| `roads`     | linha        | `class`, `name`                                   | rodovias 8, `primary` 9, `secondary` 10, `tertiary` 11, ruas 12 a 14 |
| `water`     | área e linha | `class` (`river`, `lake`, `reservoir`, …), `name` | rios e represas 8; o resto 12                                        |
| `landuse`   | área         | `class` (`park`, `cemetery`, `school`, …), `name` | 12                                                                   |
| `buildings` | área         | nenhum                                            | 14                                                                   |
| `places`    | ponto        | `class`, `name`, `population`                     | cidades com 10 mil habitantes ou mais 8; outras 10; bairros 12 a 14  |

`class` das vias é a do Overture (`motorway`, `trunk`, `primary`,
`secondary`, `tertiary`, `unclassified`, `residential`, `service`, `track`,
`path`, `footway`, `steps`, …), mais `rail` para trilho. O app escolhe a cor
e a espessura de cada uma (fase 3).

### 2.4 Atribuição

Os dados vêm do OpenStreetMap (licença ODbL) pelo Overture Maps. O arquivo
leva a atribuição nos metadados (`© colaboradores do OpenStreetMap,
Overture Maps Foundation`), e o app mostra esse texto no canto do mapa,
como a licença pede. A atribuição também vai no pacote (seção 4).

## 3. Como gerar

```sh
cd api
python3 -m venv /tmp/venv && /tmp/venv/bin/pip install pyarrow fsspec aiohttp shapely numpy pyproj
sudo apt-get install tippecanoe        # ou brew install tippecanoe
/tmp/venv/bin/python data/mapa/gerar_tiles.py data/rota-provisoria/rota.json /tmp/rota-da-luz.pmtiles
```

1. Lê a linha do GPX ao lado do manifesto e monta o corredor e a área de
   contexto.
2. Lê do S3 da AWS, com filtro de área, as vias (`transportation/segment`),
   a água (`base/water`), o uso do solo (`base/land_use`), os prédios
   (`buildings/building`) e os nomes de lugar (`divisions/division`) da
   versão do Overture fixada no script (`2026-11-18.0`). Guarda em
   `~/.cache/rota-da-luz/`.
3. Recorta cada feição na área dela, grava as camadas em GeoJSON e chama o
   tippecanoe, que corta os tiles e grava o PMTiles.

- Os mesmos dados de entrada geram o mesmo arquivo, byte a byte: o SHA-256
  só muda quando a linha ou os dados mudam, e o app não baixa de novo à toa.
- Leva uns 4 minutos na primeira vez (download de ~240 MB, quase tudo
  prédios) e menos de 1 minuto com o cache.
- Por que não baixar tiles prontos: os servidores de tiles do OpenStreetMap
  proíbem download em massa, e os do Protomaps não respondem da nuvem onde
  o projeto é desenvolvido. O Overture no S3 da AWS responde e é o mesmo
  dado que gerou o traçado provisório (F2.3).
- O arquivo não entra no git (~10 MB a cada geração). Para rodar a API no
  computador, gere uma vez ou baixe o gerado do PR.

## 4. API

### 4.1 Ao subir

- `ROUTE_TILES_FILE` diz o caminho do arquivo. Vazia: a API sobe sem mapa
  (`GET /v1/route/map` responde 404 e o pacote leva `map: null`), e em
  `APP_ENV=production` registra um aviso no log.
- Com o caminho, a API abre o arquivo, confere que é PMTiles v3 com tiles
  MVT (os 127 bytes do cabeçalho), lê a atribuição dos metadados e calcula
  o SHA-256 e o tamanho. Arquivo que não existe, que não é PMTiles, com
  outro tipo de tile ou sem atribuição (a licença pede): a API não sobe,
  com o motivo no log.
- O arquivo fica aberto e não é relido: trocar o mapa é trocar o arquivo e
  reiniciar a API, como numa versão nova.

### 4.2 `GET /v1/route/map`

```http
GET /v1/route/map
If-None-Match: "97a2e4cdafc4e527"
Range: bytes=4000000-
```

| Status | Quando                                             | Corpo                                                    |
| ------ | -------------------------------------------------- | -------------------------------------------------------- |
| `200`  | Primeira vez ou arquivo novo.                      | O arquivo inteiro.                                       |
| `206`  | Com `Range`: o app retomando um download que caiu. | O pedaço pedido.                                         |
| `304`  | O `If-None-Match` bate com o `ETag`.               | Nenhum.                                                  |
| `404`  | A API subiu sem `ROUTE_TILES_FILE`.                | `{"error":"map_not_found","message":"…"}`                |
| `416`  | `Range` fora do arquivo.                           | Nenhum.                                                  |
| `503`  | Downloads demais ao mesmo tempo (seção 4.3).       | `{"error":"overloaded","message":"…"}`, `Retry-After: 5` |

Mensagem do 404: "O mapa offline ainda não está disponível. Tente de novo
mais tarde."

| Cabeçalho        | Valor                                    |
| ---------------- | ---------------------------------------- |
| `ETag`           | `"<16 primeiros hex do SHA-256>"`, forte |
| `Cache-Control`  | `public, no-cache`                       |
| `Content-Type`   | `application/vnd.pmtiles`                |
| `Accept-Ranges`  | `bytes`                                  |
| `Content-Length` | o tamanho do corpo                       |

- **Sem gzip:** os tiles já vêm comprimidos dentro do arquivo; comprimir de
  novo gastaria CPU e não ganharia quase nada. Por isso o `ETag` é forte.
- **`Range` e `If-Range`** seguem a RFC 9110 (o `http.ServeContent` da
  biblioteca padrão faz isso): o app retoma de onde parou quando o sinal
  cai no meio, e o `If-Range` com o `ETag` garante que os pedaços são do
  mesmo arquivo.
- **Pública,** como o pacote: o mapa é o mesmo para todos.

### 4.3 Prazo e limite

O servidor dá 20 s para cada resposta sair (`writeTimeout`). Com 10 MB numa
rede de 1 Mbit/s, o download leva 80 s. Para esta rota:

- O prazo de escrita passa para **10 minutos** (via
  `http.ResponseController`), o bastante para 10 MB a ~130 kbit/s. Abaixo
  disso, o download cai e o app retoma com `Range`.
- Os downloads têm limite próprio de **64 ao mesmo tempo** por instância,
  separado das rotas rápidas: downloads lentos não podem ocupar as vagas da
  renovação de sessão e do pacote. Passou disso, `503` com `Retry-After`.

## 5. No pacote

O pacote offline ganha o campo `map` e passa ao `format` 3:

```json
{
  "map": {
    "url": "/v1/route/map",
    "bytes": 9669029,
    "sha256": "97a2e4cdafc4e527…",
    "min_zoom": 8,
    "max_zoom": 15,
    "attribution": "© colaboradores do OpenStreetMap, Overture Maps Foundation"
  }
}
```

- `sha256` tem os 64 caracteres; o `ETag` do mapa usa os 16 primeiros.
- `map` é `null` quando a API subiu sem o arquivo. O app mantém o mapa que
  já tem.
- `min_zoom`, `max_zoom` e `attribution` vêm do cabeçalho e dos metadados
  do próprio arquivo, lidos ao subir.
- Como o `ETag` do pacote é o resumo do JSON (decisão do F2.5), um mapa novo
  muda o pacote, e o app fica sabendo na próxima vez que pedir o pacote.

## 6. No app (fase 3)

1. Ao receber um pacote com `map.sha256` diferente do mapa que tem (ou sem
   mapa nenhum), baixa `map.url` para um arquivo temporário, com `Range`
   para retomar se o sinal cair.
2. Confere o SHA-256 e o tamanho. Só então troca o arquivo antigo pelo
   novo, de uma vez.
3. Abre o PMTiles do disco com `vector_map_tiles_pmtiles`, com o estilo do
   tema Sol ou Noite, e desenha a rota, os pontos e os apoios por cima.
4. A tela Pacote offline mostra o tamanho do mapa pelo `map.bytes`.

## 7. Antes de produção

1. Gerar o mapa de novo com o traçado oficial, quando ele chegar (#22).
2. Atualizar a versão do Overture no script e gerar de novo uma vez por
   temporada: ruas novas e loteamentos mudam.
3. Configurar `ROUTE_TILES_FILE` no servidor; sem ela, a API avisa no log.
4. Conferir que o app mostra a atribuição.

## 8. Testes que a implementação precisa ter

- Na leitura do arquivo: PMTiles v3 com MVT aceito, com SHA-256, tamanho,
  zooms e atribuição; arquivo que não existe, curto demais, com outra
  assinatura, outra versão, outro tipo de tile ou sem atribuição recusado.
- `GET /v1/route/map`: `200` com `ETag`, `Cache-Control`, `Content-Type`,
  `Accept-Ranges` e o arquivo inteiro; `206` com `Range`; `304` com o
  `If-None-Match` igual; `416` com `Range` fora; `404 map_not_found` sem
  arquivo; `HEAD` sem corpo; o prazo de escrita estendido; `503` com o
  limite de downloads cheio.
- No pacote: `map` com os dados do arquivo e `format` 3; `map: null` sem
  arquivo; o `ETag` do pacote muda quando só o mapa muda.
- Na API inteira: sobe sem `ROUTE_TILES_FILE`, recusa um arquivo inválido e
  avisa em produção sem mapa.
- O script de geração não tem teste automático (depende do S3 e do
  tippecanoe); a geração e as conferências ficam registradas no PR.

## 9. Fora deste escopo

- O estilo do mapa (cores, espessuras, rótulos) e o desenho no app: fase 3.
- Relevo e curvas de nível: o perfil de altitude da etapa já vem do pacote.
- Download por etapa (mapa partido em 7 arquivos): com 10 MB, um arquivo só
  é mais simples para o app e para a API.
- Hospedar o arquivo num CDN: a rota é pública e cacheável, então dá para
  pôr um na frente na fase 8 sem mudar o app.
