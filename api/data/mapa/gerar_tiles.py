"""Gera o mapa offline da rota: tiles vetoriais só do corredor, num PMTiles.

Especificação: docs/mapa-offline/README.md. Os dados vêm do Overture Maps
(que junta OpenStreetMap e outras fontes abertas; licença ODbL nas vias, na
água, no uso do solo e nos lugares), lidos direto do S3 da AWS com filtro de
área. O tippecanoe corta os tiles e grava o PMTiles.

Uso, de dentro de api/:

    python3 -m venv /tmp/venv && /tmp/venv/bin/pip install pyarrow fsspec aiohttp shapely numpy pyproj
    sudo apt-get install tippecanoe    # ou brew install tippecanoe, versão 2.17 ou mais nova
    /tmp/venv/bin/python data/mapa/gerar_tiles.py data/rota-provisoria/rota.json /tmp/rota-da-luz.pmtiles

Os downloads ficam em cache em ~/.cache/rota-da-luz/. O arquivo gerado não
entra no git: a API lê de onde ROUTE_TILES_FILE disser.
"""

import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

import fsspec
import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq
import shapely
from pyproj import Transformer

OVERTURE = "https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com"
OVERTURE_RELEASE = "2026-11-18.0"
CACHE = Path.home() / ".cache" / "rota-da-luz"
# O manifesto e o GPX ficam em api/data, como a rota provisória.
DATA_DIR = os.path.realpath(Path(__file__).parent.parent)
# Só existe uma rota. A descrição do arquivo não lê o slug do manifesto para
# nenhum texto de fora ir parar na linha de comando do tippecanoe.
ROUTE_SLUG = "rota-da-luz"

# Corredor com todos os detalhes (zoom 12 a 15), em metros de cada lado da
# linha, e área de contexto (zoom 8 a 11: rodovias, água grande, cidades).
CORRIDOR_M = 2000
CONTEXT_M = 15000

MIN_ZOOM = 8
MAX_ZOOM = 15

# Zoom mínimo de cada classe de via. Classe fora da lista: 13.
ROAD_MIN_ZOOM = {
    "motorway": 8, "trunk": 8, "primary": 9, "secondary": 10, "tertiary": 11,
    "unclassified": 12, "residential": 13, "living_street": 13, "service": 14,
    "track": 13, "path": 13, "footway": 14, "pedestrian": 13, "cycleway": 13,
    "steps": 14, "bridleway": 13,
}
# Vias que aparecem fora do corredor, na área de contexto.
CONTEXT_ROADS = {"motorway", "trunk", "primary", "secondary"}

# Zoom mínimo dos nomes de lugar. No Overture, as cidades e muitos bairros
# são "locality"; só as cidades trazem população.
PLACE_MIN_ZOOM = {"macrohood": 13, "neighborhood": 14}


def place_min_zoom(subtype, population):
    if subtype == "locality":
        if population and population >= 10000:
            return 8
        return 10 if population else 12
    return PLACE_MIN_ZOOM.get(subtype)

# Classes de uso do solo que ajudam a se orientar.
LAND_USE = {
    "residential", "commercial", "industrial", "retail", "cemetery", "park",
    "religious", "school", "hospital", "farmland", "orchard", "grass",
    "pitch", "playground", "recreation_ground", "golf_course",
}

TO_METRIC = Transformer.from_crs(4326, 31983, always_xy=True)
TO_WGS84 = Transformer.from_crs(31983, 4326, always_xy=True)


def http_fs():
    # trust_env: usa o proxy das variáveis de ambiente, se houver.
    return fsspec.filesystem("http", client_kwargs={"trust_env": True})


def list_files(prefix):
    keys, token = [], None
    while True:
        url = f"{OVERTURE}/?list-type=2&prefix={prefix}"
        if token:
            url += "&continuation-token=" + urllib.request.quote(token, safe="")
        with urllib.request.urlopen(url) as r:
            body = r.read().decode()
        keys += [k for k in re.findall(r"<Key>([^<]*)</Key>", body) if k.endswith(".parquet") or "part-" in k]
        m = re.search(r"<NextContinuationToken>([^<]*)</NextContinuationToken>", body)
        if not m:
            return keys
        token = m.group(1)


def row_groups_in_bbox(fs, key, bbox):
    """Os grupos de linhas do arquivo cujas estatísticas de bbox cruzam a área."""
    xmin, ymin, xmax, ymax = bbox
    with fs.open(f"{OVERTURE}/{key}", block_size=2**20) as f:
        md = pq.ParquetFile(f).metadata
    index = {md.schema.column(i).path: i for i in range(md.num_columns)}
    hits = []
    for rg in range(md.num_row_groups):
        st = {c: md.row_group(rg).column(index[c]).statistics for c in ("bbox.xmin", "bbox.xmax", "bbox.ymin", "bbox.ymax")}
        if st["bbox.xmin"].min <= xmax and st["bbox.xmax"].max >= xmin and st["bbox.ymin"].min <= ymax and st["bbox.ymax"].max >= ymin:
            hits.append(rg)
    return key, hits


def bbox_filter(table, bbox):
    b = table.column("bbox")
    xmin, ymin, xmax, ymax = bbox
    mask = pc.and_(
        pc.and_(pc.less_equal(pc.struct_field(b, "xmin"), xmax), pc.greater_equal(pc.struct_field(b, "xmax"), xmin)),
        pc.and_(pc.less_equal(pc.struct_field(b, "ymin"), ymax), pc.greater_equal(pc.struct_field(b, "ymax"), ymin)),
    )
    return table.filter(mask)


def load(theme, kind, columns, bbox):
    """Lê um tipo do Overture na área, com cache local."""
    tag = "_".join(f"{v:.3f}" for v in bbox)
    cache = CACHE / f"overture-{OVERTURE_RELEASE}-{theme}-{kind}-{tag}.parquet"
    if cache.exists():
        return pq.read_table(cache)
    fs = http_fs()
    prefix = f"release/{OVERTURE_RELEASE}/theme={theme}/type={kind}/"
    with concurrent.futures.ThreadPoolExecutor(16) as pool:
        found = [r for r in pool.map(lambda k: row_groups_in_bbox(fs, k, bbox), list_files(prefix)) if r[1]]
    tables = []
    for key, groups in found:
        with fs.open(f"{OVERTURE}/{key}", block_size=8 * 2**20) as f:
            pf = pq.ParquetFile(f)
            names = set(pf.schema_arrow.names)
            cols = [c for c in columns if c in names]
            for rg in groups:
                tables.append(bbox_filter(pf.read_row_group(rg, columns=cols), bbox))
    table = pa.concat_tables(tables, promote_options="default") if tables else pa.table({})
    CACHE.mkdir(parents=True, exist_ok=True)
    pq.write_table(table, cache)
    print(f"{theme}/{kind}: {table.num_rows} linhas", file=sys.stderr)
    return table


def known_file(path, folders, what):
    """O arquivo de folders que é o mesmo que path. O caminho devolvido sai da
    listagem das pastas, nunca do texto recebido: path só escolhe."""
    wanted = os.path.realpath(path)
    for folder in folders:
        for entry in sorted(os.listdir(folder)):
            candidate = os.path.join(folder, entry)
            if os.path.isfile(candidate) and os.path.realpath(candidate) == wanted:
                return candidate
    sys.exit(f"{path}: {what}")


def read_line(manifest_path):
    folders = [os.path.join(DATA_DIR, d) for d in sorted(os.listdir(DATA_DIR))]
    manifest_file = known_file(
        manifest_path, [f for f in folders if os.path.isdir(f)], f"o manifesto precisa ficar numa pasta de {DATA_DIR}"
    )
    with open(manifest_file, encoding="utf-8") as f:
        manifest = json.load(f)
    if manifest.get("slug") != ROUTE_SLUG:
        sys.exit(f"{manifest_path}: slug {manifest.get('slug')!r}, esperado {ROUTE_SLUG!r}")
    folder = os.path.dirname(manifest_file)
    gpx = known_file(os.path.join(folder, manifest["gpx_file"]), [folder], "o GPX precisa ficar na pasta do manifesto")
    # Pontos da trilha pelo nome da tag, seja qual for o namespace do GPX.
    pts = [
        (float(p.get("lon")), float(p.get("lat")))
        for p in ET.parse(gpx).getroot().iter()
        if p.tag.rsplit("}", 1)[-1] == "trkpt"
    ]
    return shapely.LineString(pts)


def to_metric(geom):
    return shapely.transform(geom, lambda xy: _apply(TO_METRIC, xy))


def to_wgs84(geom):
    return shapely.transform(geom, lambda xy: _apply(TO_WGS84, xy))


def _apply(transformer, xy):
    x, y = transformer.transform(xy[:, 0], xy[:, 1])
    out = xy.copy()
    out[:, 0], out[:, 1] = x, y
    return out


def name_of(names):
    return (names or {}).get("primary")


class Writer:
    """Grava as feições de uma camada em GeoJSON por linha, recortadas."""

    def __init__(self, folder, layer):
        self.path = Path(folder) / f"{layer}.geojsonl"
        self.file = self.path.open("w")
        self.count = 0

    def add(self, geom, props, minzoom, area):
        geom = shapely.intersection(geom, area) if not shapely.within(geom, area) else geom
        if geom.is_empty:
            return
        geom = shapely.set_precision(geom, 1e-6)
        if geom.is_empty:
            return
        props = {k: v for k, v in props.items() if v is not None}
        # mz é o zoom mínimo da feição. O tippecanoe aceitaria isso no campo
        # "tippecanoe" da feição, mas a versão 2.49 do Ubuntu lê só a
        # primeira feição quando ele aparece; o filtro de zoom_filter() faz o
        # mesmo trabalho pelo atributo.
        props["mz"] = minzoom
        feature = {"type": "Feature", "properties": props, "geometry": json.loads(shapely.to_geojson(geom))}
        self.file.write(json.dumps(feature, ensure_ascii=False, sort_keys=True) + "\n")
        self.count += 1

    def close(self):
        self.file.close()


def zoom_filter():
    """Filtro do tippecanoe que só deixa a feição nos zooms a partir do mz."""
    return {"*": ["any"] + [["all", ["==", "mz", z], [">=", "$zoom", z]] for z in range(MIN_ZOOM, MAX_ZOOM + 1)]}


def main():
    if len(sys.argv) != 3:
        sys.exit("uso: gerar_tiles.py <rota.json> <saída.pmtiles>")
    line = read_line(sys.argv[1])
    out = Path(sys.argv[2])

    metric = to_metric(line)
    corridor = to_wgs84(shapely.simplify(metric.buffer(CORRIDOR_M), 20))
    context = to_wgs84(shapely.simplify(metric.buffer(CONTEXT_M), 100))
    shapely.prepare(corridor)
    shapely.prepare(context)
    bbox = tuple(round(v, 3) for v in context.bounds)

    with tempfile.TemporaryDirectory() as tmp:
        roads = Writer(tmp, "roads")
        t = load("transportation", "segment", ["id", "subtype", "class", "names", "geometry", "bbox"], bbox)
        for subtype, cls, names, wkb in zip(*(t.column(c).to_pylist() for c in ("subtype", "class", "names", "geometry"))):
            if subtype == "water":
                continue
            if subtype == "rail":
                cls = "rail"
            geom = shapely.from_wkb(wkb)
            if cls in CONTEXT_ROADS and shapely.intersects(context, geom):
                roads.add(geom, {"class": cls, "name": name_of(names)}, ROAD_MIN_ZOOM[cls], context)
            elif shapely.intersects(corridor, geom):
                roads.add(geom, {"class": cls, "name": name_of(names)}, ROAD_MIN_ZOOM.get(cls, 13), corridor)
        roads.close()

        water = Writer(tmp, "water")
        t = load("base", "water", ["id", "subtype", "class", "names", "geometry", "bbox"], bbox)
        for subtype, cls, names, wkb in zip(*(t.column(c).to_pylist() for c in ("subtype", "class", "names", "geometry"))):
            geom = shapely.from_wkb(wkb)
            big = geom.geom_type.endswith("Polygon") and to_metric(geom).area > 1_000_000
            area = context if big or subtype in ("river", "lake", "reservoir") else corridor
            if shapely.intersects(area, geom):
                water.add(geom, {"class": subtype or cls, "name": name_of(names)}, 8 if area is context else 12, area)
        water.close()

        landuse = Writer(tmp, "landuse")
        t = load("base", "land_use", ["id", "subtype", "class", "names", "geometry", "bbox"], bbox)
        for subtype, cls, names, wkb in zip(*(t.column(c).to_pylist() for c in ("subtype", "class", "names", "geometry"))):
            if cls not in LAND_USE:
                continue
            geom = shapely.from_wkb(wkb)
            if geom.geom_type.endswith("Polygon") and shapely.intersects(corridor, geom):
                landuse.add(geom, {"class": cls, "name": name_of(names)}, 12, corridor)
        landuse.close()

        buildings = Writer(tmp, "buildings")
        t = load("buildings", "building", ["id", "geometry", "bbox"], bbox)
        for wkb in t.column("geometry").to_pylist():
            geom = shapely.from_wkb(wkb)
            if shapely.intersects(corridor, geom):
                buildings.add(geom, {}, 14, corridor)
        buildings.close()

        places = Writer(tmp, "places")
        t = load("divisions", "division", ["id", "subtype", "names", "geometry", "bbox", "population"], bbox)
        for subtype, names, population, wkb in zip(*(t.column(c).to_pylist() for c in ("subtype", "names", "population", "geometry"))):
            minzoom = place_min_zoom(subtype, population)
            geom = shapely.from_wkb(wkb)
            if minzoom is not None and name_of(names) and shapely.intersects(context, geom):
                places.add(geom, {"class": subtype, "name": name_of(names), "population": population}, minzoom, context)
        places.close()

        layers = [roads, water, landuse, buildings, places]
        filter_path = Path(tmp) / "filtro.json"
        filter_path.write_text(json.dumps(zoom_filter()))
        for w in layers:
            print(f"{w.path.stem}: {w.count} feições", file=sys.stderr)
        cmd = [
            # Nomes relativos e fixos: o tippecanoe grava a linha de comando no
            # arquivo, e caminhos temporários mudariam os bytes a cada geração.
            "tippecanoe", "--force", "--quiet", "-o", "mapa.pmtiles",
            f"--minimum-zoom={MIN_ZOOM}", f"--maximum-zoom={MAX_ZOOM}",
            "--name=Rota da Luz", f"--description=Mapa offline do corredor da rota {ROUTE_SLUG}",
            "--attribution=© colaboradores do OpenStreetMap, Overture Maps Foundation",
            "--no-tile-size-limit", "--no-feature-limit", "--drop-rate=1", "--detect-shared-borders",
            "--simplification=4", "-J", filter_path.name,
        ]
        for w in layers:
            cmd += ["-L", f"{w.path.stem}:{w.path.name}"]
        subprocess.run(cmd, check=True, cwd=tmp)
        shutil.move(Path(tmp) / "mapa.pmtiles", out)
    print(f"{out}: {out.stat().st_size} bytes", file=sys.stderr)


if __name__ == "__main__":
    main()
