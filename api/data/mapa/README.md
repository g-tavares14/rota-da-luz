# Mapa offline

O script que gera o mapa offline da rota: tiles vetoriais só do corredor,
num arquivo PMTiles ([especificação](../../../docs/mapa-offline/README.md)).
O arquivo gerado não entra no git; a API lê de onde `ROUTE_TILES_FILE`
disser.

## Gerar

Dentro de `api/`, com Python 3 e o tippecanoe (2.17 ou mais novo):

```sh
python3 -m venv /tmp/venv
/tmp/venv/bin/pip install pyarrow fsspec aiohttp shapely numpy pyproj
sudo apt-get install tippecanoe        # ou: brew install tippecanoe
/tmp/venv/bin/python data/mapa/gerar_tiles.py data/rota-provisoria/rota.json /tmp/rota-da-luz.pmtiles
```

Depois, na API: `ROUTE_TILES_FILE=/tmp/rota-da-luz.pmtiles`.

O manifesto precisa estar numa pasta de `api/data/` (como
`data/rota-provisoria/`), o GPX na mesma pasta dele, e o `slug` precisa
ser `rota-da-luz`: o script recusa o resto.

## O que saiu com a rota provisória

Em 2026-12-05, com o Overture Maps `2026-11-18.0` e o tippecanoe 2.49:

| Camada      | Feições |
| ----------- | ------- |
| `roads`     | 33.210  |
| `water`     | 1.295   |
| `landuse`   | 1.491   |
| `buildings` | 224.870 |
| `places`    | 761     |

| Zoom | Tiles | MB   |
| ---- | ----- | ---- |
| 8    | 2     | 0,03 |
| 9    | 4     | 0,07 |
| 10   | 10    | 0,14 |
| 11   | 30    | 0,20 |
| 12   | 84    | 0,33 |
| 13   | 260   | 0,70 |
| 14   | 779   | 3,62 |
| 15   | 2.196 | 4,59 |

Arquivo: 9.669.029 bytes, SHA-256 começando por `97a2e4cdafc4e527`. Gerar
de novo com os mesmos dados dá o mesmo arquivo, byte a byte.

- O tippecanoe 2.49 do Ubuntu lê só a primeira feição de cada camada quando
  ela traz o campo `"tippecanoe"` (zoom mínimo por feição). Por isso o zoom
  mínimo vai no atributo `mz`, e um filtro (`-J`) tira a feição dos zooms
  abaixo dele.
- Os dados vêm do OpenStreetMap pelo Overture (licença ODbL): o app mostra a
  atribuição que vai nos metadados do arquivo.
