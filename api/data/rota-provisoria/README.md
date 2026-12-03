# Rota provisória

Dados provisórios da Rota da Luz, até a associação mandar o traçado oficial e
os pontos de carimbo (decisão [0027](../../../docs/decisoes/0027-rota-provisoria.md),
especificação em [docs/rota](../../../docs/rota/README.md#2-dados-provisórios)).

| Arquivo               | O que é                                                                  |
| --------------------- | ------------------------------------------------------------------------ |
| `rota.json`           | Manifesto: a rota, os 9 pontos de carimbo provisórios e as 7 etapas.     |
| `rota-provisoria.gpx` | Traçado a pé gerado do OpenStreetMap, com altitude, passando pelos 9.    |
| `gerar_tracado.py`    | O script que gerou o GPX, para refazer.                                  |

Nada aqui foi conferido em campo. Tudo vai para o banco com
`provisional = true`, e o `import-route` gera junto os 64 apoios hipotéticos
(seção 2.3 da especificação), que saem antes de produção.

## Gravar no banco

Dentro de `api/`, com o banco do `docker compose` no ar:

```sh
set -a; source .env; set +a
go run ./cmd/import-route -manifest data/rota-provisoria/rota.json
```

Rodar de novo com os mesmos arquivos não muda nada nem a versão da rota.

## Como o traçado foi gerado

Em 2026-12-03, com o Overture Maps `2026-11-18.0`:

```sh
python3 -m venv /tmp/venv
/tmp/venv/bin/pip install pyarrow fsspec aiohttp shapely scipy numpy
/tmp/venv/bin/python data/rota-provisoria/gerar_tracado.py data/rota-provisoria/rota.json
```

- **Vias:** as ruas e estradas do tema de transporte do
  [Overture Maps](https://docs.overturemaps.org/guides/transportation/), que
  vêm do OpenStreetMap. O BRouter, que a especificação sugere, não estava
  acessível de onde o traçado foi gerado; a seção 2.2 aceita outro roteador a
  pé sobre o OpenStreetMap.
- **Roteador:** caminho mais curto pela malha, ponto de carimbo a ponto de
  carimbo, na ordem do manifesto. Rodovia expressa (`motorway`) e via fechada
  a pé ficam de fora; rodovia comum custa mais por metro que estrada pequena,
  para o caminho preferir estrada de terra e rua.
- **Altitude:** relevo SRTM de 1 segundo de arco (~30 m), com média móvel de
  100 m para tirar o ruído de copa de árvore e telhado. Pontos a cada 20 m no
  máximo, para a altitude acompanhar o relevo nas retas longas.

Resultado: 194 km, quase tudo em estrada municipal e rua (89 km em `tertiary`,
40 km em `unclassified`, 29 km em `residential`), 14 km em rodovia
`primary` e 10 km em `secondary`. Todos os pontos de carimbo ficam a menos de
50 m da linha, e os apoios hipotéticos a menos de 200 m.

O traçado segue ruas e estradas, não as trilhas da associação. Por isso o
aviso de fora da rota usa 300 m enquanto ele valer.

## Atribuição

O traçado vem do OpenStreetMap (© colaboradores do OpenStreetMap, licença
[ODbL](https://opendatacommons.org/licenses/odbl/)) e exige a atribuição
enquanto estiver em uso (decisão 0027).
