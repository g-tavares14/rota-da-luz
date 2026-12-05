# Modelo da rota

Como a API guarda a Rota da Luz: a linha do caminho, as etapas, as cidades,
os pontos de carimbo e os apoios (água, comida, pouso, saúde), e o que disso
vai para o pacote offline do app. É a base da fase 2 (F2.2 a F2.6) e o que as
fases 3 (app offline), 4 (carimbos) e 6 (avisos por etapa) leem.

Segue as decisões [0002](../decisoes/0002-stack-do-app-e-da-api.md) (Go,
PostgreSQL e PostGIS), [0007](../decisoes/0007-offline-primeiro.md) (o app
funciona sem internet) e [0027](../decisoes/0027-rota-provisoria.md) (rota
provisória até os dados oficiais). Os diagramas estão em
[diagramas.md](diagramas.md).

## Resumo das decisões

| Assunto           | Decisão                                                                                         |
| ----------------- | ----------------------------------------------------------------------------------------------- |
| Eixo comum        | Tudo se localiza pelo **metro na rota** (`route_m`): metros desde a largada, ao longo da linha. |
| Linha             | Uma linha só, de Mogi das Cruzes a Aparecida, com altitude. `geography(LineStringZ, 4326)`.     |
| Etapas            | Intervalos `[start_m, end_m)` da linha, de cidade a cidade. Não guardam linha própria.          |
| Cidades           | Não são tabela: o nome da cidade fica na etapa e no ponto de carimbo.                           |
| Pontos de carimbo | Um por cidade (9), com raio próprio. Identificados por `slug` (`paraibuna`).                    |
| Apoios            | Tabela `pois` com 6 tipos: água, comida, pouso, apoio, perigo e saúde.                          |
| Dados provisórios | Coluna `provisional` na rota, nos pontos e nos apoios; o pacote carrega a marca (decisão 0027). |
| Versão            | Um número por rota. Toda mudança na rota, nas etapas, nos pontos ou nos apoios soma 1.          |
| Fora da rota      | A distância do aviso vem da rota (`off_route_m`): 80 m no oficial, 300 m no provisório.         |
| Pacote offline    | A linha vai uma vez, codificada (polyline com 6 casas) e com as altitudes ao lado.              |

## 1. O que é a rota

A Rota da Luz sai da Estação Estudantes da CPTM, em Mogi das Cruzes, e
termina no Santuário Nacional, em Aparecida, passando por 9 cidades:

| #   | Cidade            | Ponto de carimbo (`slug`) |
| --- | ----------------- | ------------------------- |
| 1   | Mogi das Cruzes   | `mogi-das-cruzes`         |
| 2   | Guararema         | `guararema`               |
| 3   | Santa Branca      | `santa-branca`            |
| 4   | Paraibuna         | `paraibuna`               |
| 5   | Redenção da Serra | `redencao-da-serra`       |
| 6   | Taubaté           | `taubate`                 |
| 7   | Pindamonhangaba   | `pindamonhangaba`         |
| 8   | Roseira           | `roseira`                 |
| 9   | Aparecida         | `aparecida` (chegada)     |

O modelo tem quatro partes, todas presas à **linha da rota**:

- **Linha:** a sequência de pontos (latitude, longitude e altitude) do GPX,
  na ordem da caminhada. É a única geometria de caminho guardada.
- **Metro na rota (`route_m`):** a distância em metros, ao longo da linha,
  desde a largada até um lugar. Etapas, pontos de carimbo e apoios são
  localizados por ele. É o mesmo número que o app calcula para a posição do
  GPS (`GeometriaDaRota`, `PontosNaRota`), então "faltam 1,2 km para a água"
  é uma subtração.
- **Etapas:** trechos de um dia, de uma cidade a outra, dados pelo metro de
  início e de fim. São 7 etapas para 9 cidades: Roseira fica no meio da
  etapa 7 (Pindamonhangaba → Aparecida). Uma etapa não guarda linha: o app e
  a API cortam a linha da rota pelos metros.
- **Pontos de carimbo e apoios:** lugares fora ou em cima da linha, com
  coordenadas próprias e o metro da rota do ponto da linha mais perto.

As cidades não viram tabela porque não têm comportamento próprio: o nome
aparece na etapa ("Paraibuna → Redenção da Serra") e no ponto de carimbo. Uma
tabela só de nomes obrigaria a manter duas listas iguais.

## 2. Dados provisórios

Os arquivos oficiais (#22) não vão chegar até o fim do projeto
([decisão 0027](../decisoes/0027-rota-provisoria.md)). Até lá, a rota usa
dados provisórios, sempre marcados com `provisional = true`.

### 2.1 Pontos de carimbo provisórios

Um ponto perto do centro de cada cidade, com raio de 300 m. As coordenadas
são aproximadas (centro da sede do município, erro de até 1 km) e não foram
conferidas em campo.

| `slug`              | Nome no app                 | Latitude | Longitude |
| ------------------- | --------------------------- | -------- | --------- |
| `mogi-das-cruzes`   | Centro de Mogi das Cruzes   | -23.5229 | -46.1881  |
| `guararema`         | Centro de Guararema         | -23.4150 | -46.0350  |
| `santa-branca`      | Centro de Santa Branca      | -23.3967 | -45.8836  |
| `paraibuna`         | Centro de Paraibuna         | -23.3864 | -45.6622  |
| `redencao-da-serra` | Centro de Redenção da Serra | -23.2660 | -45.5393  |
| `taubate`           | Centro de Taubaté           | -23.0262 | -45.5558  |
| `pindamonhangaba`   | Centro de Pindamonhangaba   | -22.9246 | -45.4613  |
| `roseira`           | Centro de Roseira           | -22.8981 | -45.3053  |
| `aparecida`         | Santuário de Aparecida      | -22.8513 | -45.2342  |

O de Redenção da Serra saiu de -23.2647, -45.5422 para a rua mais perto
(~330 m a leste) no F2.3: o ponto antigo não tinha rua a menos de 300 m, e a
geofence de 300 m nunca alcançaria quem anda pela linha.

Em linha reta, os 9 pontos somam ~143 km. A rota a pé tem ~200 km, então o
traçado gerado deve ficar perto disso; muito abaixo indica que o roteador
cortou caminho por rodovia.

### 2.2 Traçado provisório

O traçado provisório é gerado uma vez por um roteador a pé sobre o
OpenStreetMap (BRouter, perfil de caminhada), passando pelos 9 pontos na
ordem da tabela acima. O BRouter devolve GPX com altitude (do relevo SRTM),
que é o que o `import-route` (F2.3) lê.

- O GPX gerado fica no repositório, junto com a lista de etapas e os pontos
  de carimbo, em [`api/data/rota-provisoria/`](../../api/data/rota-provisoria/README.md),
  com o script que o gerou e o comando para refazer.
- O BRouter não estava acessível de onde o F2.3 gerou o traçado. O que está
  lá saiu de um roteador a pé simples sobre as vias do OpenStreetMap (pelo
  tema de transporte do Overture Maps), com altitude do SRTM: 194 km.
- Estrada boa para carro e caminho de romeiro não são a mesma coisa: o
  traçado provisório segue ruas e estradas, não as trilhas da associação.
  Por isso o aviso de fora da rota usa 300 m enquanto ele valer.
- Se o BRouter não estiver acessível, outro roteador a pé sobre o
  OpenStreetMap serve, desde que o GPX traga altitude.

### 2.3 Apoios provisórios

Cenário hipotético, para as telas e os testes terem o que mostrar: o
`import-route` gera os apoios abaixo junto com a rota provisória, todos com
`provisional = true` e sem telefone. Nenhum nome é de estabelecimento real.

**Nas cidades.** Em cada uma das 9 cidades, 4 apoios em volta do ponto de
carimbo, deslocados ~110 m (0,001°) para não ficarem um em cima do outro no
mapa:

| `kind`    | Deslocamento    | Nome                 | Descrição                                   |
| --------- | --------------- | -------------------- | ------------------------------------------- |
| `water`   | 0,001° ao norte | Água no centro       | Local aproximado, ainda não conferido.      |
| `food`    | 0,001° ao sul   | Comida no centro     | Local aproximado, ainda não conferido.      |
| `lodging` | 0,001° a leste  | Pouso no centro      | Local aproximado, ainda não conferido.      |
| `health`  | 0,001° a oeste  | Atendimento de saúde | Local aproximado. Em emergência, ligue 192. |

**Pelo caminho.** Em cada uma das 7 etapas, 4 apoios em cima da linha, na
fração da etapa indicada (`ST_LineInterpolatePoint` no metro
`start_m + fração × (end_m − start_m)`):

| Fração | `kind`    | Nome              | Descrição                                    |
| ------ | --------- | ----------------- | -------------------------------------------- |
| 1/4    | `water`   | Água no caminho   | Local aproximado, ainda não conferido.       |
| 2/5    | `hazard`  | Trecho de rodovia | Use o acostamento, de frente para os carros. |
| 1/2    | `support` | Ponto de apoio    | Local aproximado, ainda não conferido.       |
| 3/4    | `food`    | Comida no caminho | Local aproximado, ainda não conferido.       |

São 36 apoios nas cidades e 28 pelo caminho, 64 no total. O `import-route`
só gera os apoios hipotéticos com a rota provisória e numa base sem apoios;
com o traçado oficial, nada é gerado.

O de saúde é o que mais engana se ficar: alguém com problema pode andar até
um lugar que não existe. Por isso a descrição manda ligar para o 192 e ele é
o primeiro a sair na lista "Antes de produção".

### 2.4 Antes de produção

Lista do que precisa acontecer antes de abrir o app para os peregrinos:

1. Receber da associação o traçado oficial (GPX ou KML) e a lista dos pontos
   de carimbo com coordenadas (#22).
2. Rodar o `import-route` com o arquivo oficial. A rota passa a
   `provisional = false` e `off_route_m = 80`.
3. Conferir cada ponto de carimbo no lugar (teste de campo, F8.4) e corrigir
   pelo painel (F5.5): coordenadas do local onde se carimba, raio de 100 m e
   `provisional = false`.
4. Apagar os 64 apoios hipotéticos (seção 2.3), começando pelos de saúde, e
   cadastrar os oficiais (água, pousadas, hospitais, com telefone).
5. Confirmar que o log da API em produção não traz mais o aviso de rota
   provisória (seção 5.3) e que o pacote sai com `provisional: false` em
   tudo.
6. Se o traçado oficial também vier do OpenStreetMap, manter a atribuição; se
   não, ela continua só no mapa (F2.6).

## 3. Banco

PostgreSQL com PostGIS (a imagem `postgis/postgis` já é a do `compose` e do
CI). Nomes em inglês. Coordenadas em `geography` WGS 84 (SRID 4326):
distâncias saem em metros sem escolher projeção.

### 3.1 `routes`

| Coluna          | Tipo                          | O que é                                                                    |
| --------------- | ----------------------------- | -------------------------------------------------------------------------- |
| `id`            | `smallint` identity, PK       | Número interno.                                                            |
| `slug`          | `text` único                  | `rota-da-luz`. Nome estável usado no pacote e no `ETag`.                   |
| `name`          | `text`                        | "Rota da Luz".                                                             |
| `geog`          | `geography(LineStringZ,4326)` | A linha, com altitude em metros no Z.                                      |
| `length_m`      | `integer`                     | `ST_Length(geog)`, arredondado.                                            |
| `off_route_m`   | `smallint`                    | Distância da linha que dispara o aviso de fora da rota. Entre 30 e 1000.   |
| `provisional`   | `boolean`                     | Se o traçado é o provisório (seção 2).                                     |
| `source_file`   | `text`                        | Nome do arquivo importado.                                                 |
| `source_sha256` | `text`                        | SHA-256 do arquivo importado, para saber qual versão do GPX está no banco. |
| `version`       | `integer`                     | Versão do pacote (seção 5). Começa em 1.                                   |
| `updated_at`    | `timestamptz`                 | Última mudança em qualquer dado da rota.                                   |

Só existe uma rota hoje. A tabela aceita outras (outra rota de peregrinação
da associação) sem mudar o modelo.

### 3.2 `stages`

| Coluna       | Tipo                               | O que é                                             |
| ------------ | ---------------------------------- | --------------------------------------------------- |
| `route_id`   | `smallint` → `routes`, apaga junto | A rota.                                             |
| `number`     | `smallint`                         | 1, 2, 3… PK com `route_id`.                         |
| `start_town` | `text`                             | Cidade de saída ("Paraibuna").                      |
| `end_town`   | `text`                             | Cidade de chegada ("Redenção da Serra").            |
| `start_m`    | `integer`                          | Metro da rota onde a etapa começa.                  |
| `end_m`      | `integer`, maior que `start_m`     | Metro da rota onde a etapa termina.                 |
| `ascent_m`   | `smallint`                         | Subida acumulada (seção 4.3).                       |
| `min_alt_m`  | `smallint`                         | Menor altitude da etapa.                            |
| `max_alt_m`  | `smallint`                         | Maior altitude da etapa.                            |
| `note`       | `text` nulo, até 200 caracteres    | Dica fixa da etapa ("Pouca sombra do km 18 ao 24"). |

As etapas cobrem a linha inteira, sem buraco nem sobra: a primeira começa no
0, cada uma começa onde a anterior termina e a última termina em
`routes.length_m`. O `import-route` confere isso antes de gravar.

Avisos do dia por etapa (trecho alagado, obra), criados pelo painel, são do
F6.8 e não ficam aqui: `note` é o que vale para toda caminhada.

### 3.3 `stamp_points`

| Coluna        | Tipo                        | O que é                                                              |
| ------------- | --------------------------- | -------------------------------------------------------------------- |
| `id`          | `uuid` PK                   | Chave usada pelos carimbos (F4.4).                                   |
| `route_id`    | `smallint` → `routes`       | A rota. Não apaga em cascata: carimbos dependem do ponto.            |
| `slug`        | `text`, único na rota       | `paraibuna`. Vai no QR assinado (F4.3) e no endereço da tela do app. |
| `town`        | `text`                      | Cidade ("Paraibuna").                                                |
| `name`        | `text`, até 60 caracteres   | Onde se carimba ("Paróquia São José"; provisório: "Centro de …").    |
| `seal_label`  | `text` nulo                 | Nome quebrado para caber no selo ("Pindamo-\nnhangaba").             |
| `geog`        | `geography(Point,4326)`     | Onde fica.                                                           |
| `radius_m`    | `smallint`, entre 30 e 1000 | Raio da geofence. 100 m no oficial, 300 m no provisório.             |
| `route_m`     | `integer`                   | Metro da rota do ponto da linha mais perto (seção 4.2).              |
| `is_final`    | `boolean`                   | Aparecida. No máximo um por rota.                                    |
| `provisional` | `boolean`                   | Se as coordenadas são as provisórias.                                |
| `updated_at`  | `timestamptz`               |                                                                      |

A ordem dos pontos é a do `route_m`. As regras antifraude (F4.5) usam essa
ordem e a distância entre pontos ao longo da rota.

### 3.4 `pois`

| Coluna        | Tipo                      | O que é                                                    |
| ------------- | ------------------------- | ---------------------------------------------------------- |
| `id`          | `uuid` PK                 |                                                            |
| `route_id`    | `smallint` → `routes`     | A rota. Apaga junto.                                       |
| `kind`        | `text`                    | `water`, `food`, `lodging`, `support`, `hazard`, `health`. |
| `name`        | `text`, até 60 caracteres | "Bica pública", "Santa Casa de Paraibuna".                 |
| `description` | `text` nulo, até 140      | "Use o acostamento, de frente para os carros."             |
| `phone`       | `text` nulo, E.164        | Telefone de pousada ou hospital.                           |
| `geog`        | `geography(Point,4326)`   | Onde fica.                                                 |
| `route_m`     | `integer`                 | Metro da rota do ponto da linha mais perto.                |
| `provisional` | `boolean`                 | Se o local é aproximado.                                   |
| `updated_at`  | `timestamptz`             |                                                            |

Os tipos e o que o app mostra:

| `kind`    | No app (`TipoDePonto`) | Exemplos                                      |
| --------- | ---------------------- | --------------------------------------------- |
| `water`   | `agua`                 | Bica, posto com água liberada.                |
| `food`    | `comida`               | Mercearia, restaurante.                       |
| `lodging` | `pouso`                | Pousada, casa de acolhida.                    |
| `support` | `apoio`                | Abrigo, ponto de apoio da associação.         |
| `hazard`  | `perigo`               | Travessia de rodovia, trecho sem acostamento. |
| `health`  | `saude` (novo no app)  | Hospital, pronto-socorro, UBS.                |

Os pontos de carimbo não são `pois`: o app mostra os dois na mesma lista
"à frente", mas o carimbo tem raio, ordem e regras próprias.

### 3.5 Índices

- `stamp_points (route_id, route_m)` e `pois (route_id, route_m)`: o pacote
  e o painel leem tudo em ordem da rota.
- Sem índice espacial (GiST) por enquanto: nenhuma consulta procura "o mais
  perto de uma coordenada" no banco. Quem precisar (painel com mapa,
  antifraude) cria na sua entrega.

## 4. Como os números são calculados

O `import-route` (F2.3) calcula tudo na hora de gravar, dentro do
PostgreSQL. O app e o painel só leem.

### 4.1 A linha

1. Lê os pontos do GPX na ordem, com a altitude.
2. Simplifica com Douglas-Peucker a 2 m numa projeção em metros (SIRGAS
   2000 / UTM 23S, EPSG 31983), **contando a altitude** na distância, e
   guarda os pontos que ficam com as coordenadas e a altitude originais. Um
   GPS grava um ponto a cada poucos metros; a 2 m a linha perde pontos sem
   mudar o desenho nem a distância de forma visível. O `ST_Simplify` do
   PostGIS não serve aqui: ele só olha X e Y e, numa rua reta que sobe e
   desce, tiraria o alto do morro e a subida da etapa.
3. Grava em `routes.geog` e calcula `length_m = ST_Length(geog)` (no
   elipsoide, sem a altitude).

### 4.2 O metro na rota de um lugar

Para um ponto de carimbo ou apoio: `route_m = ST_LineLocatePoint(linha,
lugar) × length_m`, arredondado para o metro. É o ponto da linha mais perto
do lugar.

- Um lugar a mais de **500 m** da linha é recusado pelo `import-route` e
  pelo painel, com o nome dele na mensagem: quase sempre é coordenada
  trocada ou de outra cidade.
- Numa rota que volta perto de si mesma, o ponto da linha mais perto pode
  ser o da passagem errada. A Rota da Luz não faz isso hoje; se o traçado
  oficial fizer, o teste da seção 9 que confere a ordem dos carimbos falha.

### 4.3 Etapas

- `start_m` e `end_m` vêm dos pontos de carimbo das cidades de saída e de
  chegada: a etapa 4 vai do `route_m` de `paraibuna` ao de
  `redencao-da-serra`. A primeira etapa começa em 0 e a última termina em
  `length_m`, mesmo que o primeiro e o último ponto de carimbo fiquem alguns
  metros para dentro da linha.
- Altitude: a linha da etapa é amostrada a cada 100 m (`ST_LineSubstring` e
  `ST_LineInterpolatePoints`). `min_alt_m` e `max_alt_m` são o menor e o
  maior valor das amostras; `ascent_m` é a soma das subidas entre amostras
  seguidas. Amostrar a cada 100 m tira o ruído da altitude do GPS, que
  somaria centenas de metros de subida que não existem.
- A lista das etapas (número, cidade de saída e cidade de chegada) é uma
  entrada do `import-route`, ao lado do GPX. A provisória é a do design:

| Etapa | Saída             | Chegada           |
| ----- | ----------------- | ----------------- |
| 1     | Mogi das Cruzes   | Guararema         |
| 2     | Guararema         | Santa Branca      |
| 3     | Santa Branca      | Paraibuna         |
| 4     | Paraibuna         | Redenção da Serra |
| 5     | Redenção da Serra | Taubaté           |
| 6     | Taubaté           | Pindamonhangaba   |
| 7     | Pindamonhangaba   | Aparecida         |

## 5. Versão e mudanças

### 5.1 Quem escreve

| Quem                  | O que muda                                                             |
| --------------------- | ---------------------------------------------------------------------- |
| `import-route` (F2.3) | Linha e etapas; na primeira carga, também os pontos de carimbo.        |
| Painel (F5.5)         | Coordenadas, raio, nome e `provisional` dos pontos de carimbo; apoios. |

Depois da primeira carga, os pontos de carimbo mudam só pelo painel. Um
`import-route` novo troca a linha e as etapas e recalcula o `route_m` de
todos os pontos e apoios que já estão no banco; se algum ficar a mais de
500 m da linha nova, nada é gravado e o comando lista quais.

Trocar os pontos de carimbo pelo arquivo de novo (opção do comando) só é
aceito enquanto nenhum carimbo usa a tabela (F4.4): depois disso, apagar um
ponto apagaria a história de quem já passou por ele.

### 5.2 Versão

- `routes.version` soma 1 a cada mudança em `routes`, `stages`,
  `stamp_points` ou `pois` daquela rota, **na mesma transação** da mudança,
  junto com `updated_at`. Quem escreve faz isso no serviço, não por gatilho:
  é um `UPDATE` só e fica à vista no código.
- O pacote offline (F2.4) usa a versão no `ETag`
  (`W/"rota-da-luz-v12-3f9a1c2b7d4e"`, com um resumo do JSON do pacote) e o app pergunta com `If-None-Match`:
  sem mudança, `304` e nada desce ([pacote offline](../pacote-offline/README.md#4-versão-e-etag)).

### 5.3 Aviso de rota provisória

Com `APP_ENV=production`, a API registra no log ao subir, em nível de aviso,
se a rota ou algum ponto de carimbo ainda é provisório ("rota provisória em
produção: 9 pontos de carimbo sem coordenada oficial"). Não impede a API de
subir: o piloto pode precisar dela assim.

## 6. O que vai para o pacote offline

Esta é a parte da rota no pacote. O envelope, o `ETag`, a compressão e o
cache estão na [especificação do pacote offline](../pacote-offline/README.md)
(F2.4); primeiros socorros e números de emergência entram no F2.5, e os
avisos por etapa no F6.8.

```json
{
  "route": {
    "slug": "rota-da-luz",
    "name": "Rota da Luz",
    "version": 12,
    "provisional": true,
    "length_m": 201345,
    "off_route_m": 300,
    "line": "polyline6 da linha",
    "elevations_m": [742, 745, 751]
  },
  "stages": [
    {
      "number": 4,
      "start_town": "Paraibuna",
      "end_town": "Redenção da Serra",
      "start_m": 87000,
      "end_m": 114000,
      "ascent_m": 280,
      "min_alt_m": 640,
      "max_alt_m": 870,
      "note": "Pouca sombra do km 18 ao 24. Leve 2 litros de água."
    }
  ],
  "stamp_points": [
    {
      "id": "8f14e45f-…",
      "slug": "paraibuna",
      "town": "Paraibuna",
      "name": "Centro de Paraibuna",
      "seal_label": null,
      "lat": -23.3864,
      "lon": -45.6622,
      "radius_m": 300,
      "route_m": 87000,
      "is_final": false,
      "provisional": true
    }
  ],
  "pois": [
    {
      "id": "c9f0f895-…",
      "kind": "water",
      "name": "Bica pública",
      "description": null,
      "phone": null,
      "lat": -23.31,
      "lon": -45.6,
      "route_m": 102800,
      "provisional": false
    }
  ]
}
```

- **`line`:** a linha no formato _encoded polyline_ com 6 casas decimais
  (o mesmo do OSRM e do Valhalla, ~0,1 m de precisão). Ocupa poucos bytes
  por ponto, contra dezenas no GeoJSON.
- **`elevations_m`:** a altitude de cada ponto da linha, inteira, na mesma
  ordem. Vai separada porque o polyline só guarda latitude e longitude.
- Números em metros inteiros e coordenadas com no máximo 6 casas (~0,1 m).
- Com ~5 mil pontos depois da simplificação, a parte da rota deve ficar em
  dezenas de KB com gzip. O F2.4 mede e anota o tamanho real.

## 7. No app

O app grava o pacote no banco local (F3.1) e monta tudo a partir dele:

| Na tela                                      | De onde vem                                                                |
| -------------------------------------------- | -------------------------------------------------------------------------- |
| Linha no mapa, posição na rota, fora da rota | `line` → `GeometriaDaRota`; limite de `off_route_m`.                       |
| Lista de etapas e km de cada uma             | `stages`; km = `(end_m − start_m) / 1000`.                                 |
| Etapa de hoje e % feito                      | A etapa cujo intervalo contém o `metrosFeitos` da posição.                 |
| "passa por Roseira"                          | Pontos de carimbo com `route_m` dentro da etapa e fora das pontas.         |
| Perfil de altitude da etapa                  | `elevations_m` dos pontos da linha entre `start_m` e `end_m`.              |
| Subida, altitude mínima e máxima             | `ascent_m`, `min_alt_m`, `max_alt_m`.                                      |
| "Água · 1,2 km", lista "à frente"            | `pois` e `stamp_points` em `PontosNaRota`, pelo `route_m`.                 |
| Passaporte (9 carimbos)                      | `stamp_points` em ordem de `route_m`; `seal_label` ou `town` no selo.      |
| Aviso de dados aproximados                   | `provisional` na rota ou em algum ponto: uma linha na tela Pacote offline. |

O texto do aviso na tela Pacote offline: "Traçado e pontos de carimbo
aproximados. Os oficiais da associação entram numa próxima versão."

## 8. Dados pessoais

Nada aqui é dado pessoal: a rota, as etapas, os pontos e os apoios são
públicos. O telefone em `pois.phone` é de estabelecimento (pousada,
hospital), nunca de pessoa. As posições dos peregrinos ficam em outra tabela
(F6.6) e seguem a [decisão 0016](../decisoes/0016-dados-pessoais-lgpd.md).

## 9. Testes que a implementação precisa ter

Na migração (F2.2):

- A migração aplica e reverte sem erro, com o PostGIS ligado por ela
  (`CREATE EXTENSION IF NOT EXISTS postgis`).
- `radius_m` fora de 30–1000, `kind` desconhecido, `end_m <= start_m` e
  dois `is_final` na mesma rota são recusados pelo banco.

No `import-route` (F2.3), com um GPX pequeno de teste e com o provisório:

- `length_m` bate com a soma das distâncias entre os pontos, com erro menor
  que 0,5%.
- As etapas cobrem a linha inteira: a primeira começa em 0, cada uma começa
  onde a anterior termina e a última termina em `length_m`.
- Os 9 pontos de carimbo saem em ordem de `route_m` igual à ordem das
  cidades.
- Um ponto a mais de 500 m da linha faz o comando falhar sem gravar nada,
  com o `slug` na mensagem.
- Importar o mesmo arquivo duas vezes não muda nada, nem a versão.
- Com a rota provisória numa base vazia, saem 64 apoios hipotéticos, todos
  `provisional`, sem telefone e a menos de 500 m da linha; com o traçado
  oficial, nenhum.
- Importar um arquivo diferente soma 1 na versão e recalcula o `route_m` dos
  pontos e apoios.
- A simplificação mantém a altitude dos pontos que ficam.
- `ascent_m` de uma linha de teste com subida conhecida (rampa de 100 m)
  sai 100, e o ruído de ±5 m a cada 10 m não soma subida.

No pacote (F2.4): a linha decodificada do `line` tem o mesmo número de
pontos que `elevations_m`, e um ponto decodificado fica a menos de 0,2 m do
original.

## 10. Fora deste escopo

- Formato completo do pacote, `ETag` e compressão: [pacote offline](../pacote-offline/README.md) (F2.4).
- Primeiros socorros e números de emergência (F2.5).
- Tiles do mapa offline: [mapa offline](../mapa-offline/README.md) (F2.6).
- Avisos por etapa criados no painel (F6.8).
- Geofence, QR e regras dos carimbos (F4.1).
- Desativar um ponto de carimbo sem apagar (quando a associação mudar um
  local de carimbo de verdade): entra com o painel dos pontos (F5.5).
- Variantes da rota (trecho alternativo, rota de bicicleta diferente da a
  pé). Hoje a pé e de bicicleta seguem a mesma linha.
