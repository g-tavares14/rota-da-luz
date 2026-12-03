"""Gera o traçado provisório da Rota da Luz (docs/rota/README.md, seção 2.2).

Roteador a pé simples sobre as ruas e estradas do OpenStreetMap, lidas do
tema de transporte do Overture Maps (que vem do OpenStreetMap, licença ODbL),
passando pelos pontos de carimbo do manifesto na ordem. A altitude de cada
ponto vem do relevo SRTM de 1 segundo de arco (tiles "skadi" da AWS).

Uso, de dentro de api/:

    python3 -m venv /tmp/venv && /tmp/venv/bin/pip install pyarrow fsspec aiohttp shapely scipy numpy
    /tmp/venv/bin/python data/rota-provisoria/gerar_tracado.py

Lê o rota.json desta pasta e grava o GPX, com o nome do gpx_file do
manifesto, também nesta pasta. Os downloads ficam em
cache em ~/.cache/rota-da-luz/. Com os mesmos dados de entrada, o GPX sai
igual byte a byte (sem data dentro), e o import-route não vê mudança.
"""

import concurrent.futures
import gzip
import json
import math
import re
import sys
import urllib.request
from pathlib import Path

import fsspec
import numpy as np
import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq
import shapely
import shapely.ops
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components, dijkstra

OVERTURE = "https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com"
OVERTURE_RELEASE = "2026-11-18.0"
SEGMENTS = f"release/{OVERTURE_RELEASE}/theme=transportation/type=segment/"
SRTM = "https://s3.amazonaws.com/elevation-tiles-prod/skadi"
CACHE = Path.home() / ".cache" / "rota-da-luz"

# Margem em volta dos pontos de carimbo para as ruas lidas, em graus.
MARGIN_DEG = 0.15

# Quanto cada tipo de via "custa" por metro, para o caminho preferir
# estradas pequenas a rodovias. Rodovia expressa (motorway) é proibida a pé.
CLASS_COST = {
    "trunk": 3.0,
    "primary": 1.6,
    "secondary": 1.3,
    "tertiary": 1.1,
    "service": 1.2,
    "steps": 1.3,
    "unknown": 1.5,
}
FORBIDDEN_CLASSES = {"motorway"}

# Distância máxima entre pontos do GPX, em metros: trechos retos longos são
# divididos para a altitude acompanhar o relevo.
DENSIFY_M = 20.0

# Janela da média móvel da altitude, em metros. O SRTM mede a superfície
# (copa de árvore, telhado) e tem ruído de alguns metros, que somaria subida
# que não existe; morros de verdade são bem maiores que 100 m.
SMOOTH_WINDOW_M = 100.0

EARTH_RADIUS_M = 6371008.8


def http_fs():
    # trust_env: usa o proxy das variáveis de ambiente, se houver.
    return fsspec.filesystem("http", client_kwargs={"trust_env": True})


def list_segment_files():
    with urllib.request.urlopen(f"{OVERTURE}/?list-type=2&prefix={SEGMENTS}") as r:
        body = r.read().decode()
    return re.findall(r"<Key>([^<]*)</Key>", body)


def bbox_filter(table, bbox):
    b = table.column("bbox")
    xmin, ymin, xmax, ymax = bbox
    mask = pc.and_(
        pc.and_(pc.less_equal(pc.struct_field(b, "xmin"), xmax), pc.greater_equal(pc.struct_field(b, "xmax"), xmin)),
        pc.and_(pc.less_equal(pc.struct_field(b, "ymin"), ymax), pc.greater_equal(pc.struct_field(b, "ymax"), ymin)),
    )
    return table.filter(mask)


def row_groups_in_bbox(fs, key, bbox):
    """Os grupos de linhas do arquivo cujas estatísticas de bbox cruzam a área."""
    xmin, ymin, xmax, ymax = bbox
    with fs.open(f"{OVERTURE}/{key}", block_size=2**20) as f:
        md = pq.ParquetFile(f).metadata
    index = {md.schema.column(i).path: i for i in range(md.num_columns)}
    hits = []
    for rg in range(md.num_row_groups):
        stats = {c: md.row_group(rg).column(index[c]).statistics for c in ("bbox.xmin", "bbox.xmax", "bbox.ymin", "bbox.ymax")}
        if (stats["bbox.xmin"].min <= xmax and stats["bbox.xmax"].max >= xmin
                and stats["bbox.ymin"].min <= ymax and stats["bbox.ymax"].max >= ymin):
            hits.append(rg)
    return key, hits


def load_roads(bbox):
    """Lê do Overture as vias (subtype road) da área, com cache local."""
    cache = CACHE / f"overture-{OVERTURE_RELEASE}-{'_'.join(f'{v:.2f}' for v in bbox)}.parquet"
    if cache.exists():
        return pq.read_table(cache)
    fs = http_fs()
    with concurrent.futures.ThreadPoolExecutor(16) as pool:
        found = [r for r in pool.map(lambda k: row_groups_in_bbox(fs, k, bbox), list_segment_files()) if r[1]]
    columns = ["id", "subtype", "class", "connectors", "access_restrictions", "geometry", "bbox"]
    tables = []
    for key, groups in found:
        with fs.open(f"{OVERTURE}/{key}", block_size=8 * 2**20) as f:
            pf = pq.ParquetFile(f)
            for rg in groups:
                t = bbox_filter(pf.read_row_group(rg, columns=columns), bbox)
                tables.append(t.filter(pc.equal(t.column("subtype"), "road")))
    table = pa.concat_tables(tables)
    CACHE.mkdir(parents=True, exist_ok=True)
    pq.write_table(table, cache)
    return table


def foot_denied(restrictions):
    """Se a via é fechada a pé. Mão única (heading) não vale para pedestre."""
    for r in restrictions or []:
        when = r.get("when") or {}
        if r.get("access_type") != "denied" or when.get("heading") or when.get("using") or when.get("recognized"):
            continue
        if when.get("during") or when.get("vehicle"):
            continue
        modes = when.get("mode")
        if modes is None or "foot" in modes:
            return True
    return False


def length_m(coords):
    """Comprimento de uma linha (lon, lat) no globo, em metros."""
    lon = np.radians(coords[:, 0])
    lat = np.radians(coords[:, 1])
    dlat = np.diff(lat)
    dlon = np.diff(lon)
    h = np.sin(dlat / 2) ** 2 + np.cos(lat[:-1]) * np.cos(lat[1:]) * np.sin(dlon / 2) ** 2
    return 2 * EARTH_RADIUS_M * np.arcsin(np.sqrt(h))


def build_graph(table):
    """Grafo das vias: nós são os conectores do Overture e arestas são os
    pedaços de via entre conectores seguidos."""
    node_id = {}
    node_xy = []
    edges_from, edges_to, edges_cost, edges_geom, edges_class = [], [], [], [], []

    def node(cid, xy):
        if cid not in node_id:
            node_id[cid] = len(node_xy)
            node_xy.append(xy)
        return node_id[cid]

    classes = table.column("class").to_pylist()
    connectors = table.column("connectors").to_pylist()
    restrictions = table.column("access_restrictions").to_pylist()
    geoms = shapely.from_wkb(table.column("geometry").to_numpy(zero_copy_only=False))
    for cls, conns, restr, geom in zip(classes, connectors, restrictions, geoms):
        if cls in FORBIDDEN_CLASSES or foot_denied(restr) or not conns or len(conns) < 2:
            continue
        cost = CLASS_COST.get(cls, 1.0)
        conns = sorted(conns, key=lambda c: c["at"])
        for a, b in zip(conns, conns[1:]):
            if b["at"] <= a["at"]:
                continue
            piece = shapely.ops.substring(geom, a["at"], b["at"], normalized=True)
            coords = np.asarray(piece.coords)[:, :2]
            if len(coords) < 2:
                continue
            u = node(a["connector_id"], coords[0])
            v = node(b["connector_id"], coords[-1])
            if u == v:
                continue
            d = float(length_m(coords).sum())
            edges_from.append(u)
            edges_to.append(v)
            edges_cost.append(max(d * cost, 0.01))
            edges_geom.append(coords)
            edges_class.append(cls)
    return np.asarray(node_xy), edges_from, edges_to, edges_cost, edges_geom, edges_class


def shortest_path(graph, source, target):
    _, pred = dijkstra(graph, directed=False, indices=source, return_predecessors=True)
    if pred[target] < 0:
        raise RuntimeError(f"sem caminho entre os nós {source} e {target}")
    path = [target]
    while path[-1] != source:
        path.append(pred[path[-1]])
    return path[::-1]


def path_coords(path, edge_index, edges_geom, by_class=None, edges_class=None):
    out = []
    for u, v in zip(path, path[1:]):
        i, forward = edge_index[(u, v)]
        if by_class is not None:
            by_class[edges_class[i]] = by_class.get(edges_class[i], 0.0) + float(length_m(edges_geom[i]).sum())
        coords = edges_geom[i] if forward else edges_geom[i][::-1]
        out.extend(coords if not out else coords[1:])
    return np.asarray(out)


def densify(coords):
    out = [coords[0]]
    seg = length_m(coords)
    for (a, b), d in zip(zip(coords, coords[1:]), seg):
        n = max(1, math.ceil(d / DENSIFY_M))
        for k in range(1, n + 1):
            out.append(a + (b - a) * k / n)
    return np.asarray(out)


class Elevation:
    """Altitude do SRTM de 1 segundo de arco, com interpolação bilinear."""

    SIZE = 3601

    def __init__(self):
        self.tiles = {}

    def tile(self, lat0, lon0):
        name = f"{'S' if lat0 < 0 else 'N'}{abs(lat0):02d}{'W' if lon0 < 0 else 'E'}{abs(lon0):03d}"
        if name not in self.tiles:
            path = CACHE / f"{name}.hgt"
            if not path.exists():
                CACHE.mkdir(parents=True, exist_ok=True)
                with urllib.request.urlopen(f"{SRTM}/{name[:3]}/{name}.hgt.gz") as r:
                    path.write_bytes(gzip.decompress(r.read()))
            data = np.fromfile(path, dtype=">i2").reshape(self.SIZE, self.SIZE).astype(float)
            self.tiles[name] = data
        return self.tiles[name]

    def at(self, lon, lat):
        lat0, lon0 = math.floor(lat), math.floor(lon)
        data = self.tile(lat0, lon0)
        # Linha 0 é a borda norte do tile.
        row = (lat0 + 1 - lat) * (self.SIZE - 1)
        col = (lon - lon0) * (self.SIZE - 1)
        r0, c0 = min(int(row), self.SIZE - 2), min(int(col), self.SIZE - 2)
        fr, fc = row - r0, col - c0
        top = data[r0, c0] * (1 - fc) + data[r0, c0 + 1] * fc
        bottom = data[r0 + 1, c0] * (1 - fc) + data[r0 + 1, c0 + 1] * fc
        return top * (1 - fr) + bottom * fr


def smooth(coords, elevations):
    """Média móvel da altitude numa janela de SMOOTH_WINDOW_M ao longo da linha."""
    dist = np.concatenate([[0.0], np.cumsum(length_m(coords))])
    ele = np.asarray(elevations)
    prefix = np.concatenate([[0.0], np.cumsum(ele)])
    lo = np.searchsorted(dist, dist - SMOOTH_WINDOW_M / 2, side="left")
    hi = np.searchsorted(dist, dist + SMOOTH_WINDOW_M / 2, side="right")
    return (prefix[hi] - prefix[lo]) / (hi - lo)


def write_gpx(path, coords, elevations):
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<gpx version="1.1" creator="rota-da-luz gerar_tracado.py" xmlns="http://www.topografix.com/GPX/1/1">',
        "  <metadata>",
        "    <name>Rota da Luz (traçado provisório)</name>",
        "    <desc>Traçado provisório gerado das vias do OpenStreetMap (via Overture Maps "
        f"{OVERTURE_RELEASE}) e altitudes do SRTM. Não é o traçado oficial da associação.</desc>",
        "    <copyright author=\"colaboradores do OpenStreetMap\"><license>https://opendatacommons.org/licenses/odbl/</license></copyright>",
        "  </metadata>",
        "  <trk>",
        "    <name>Rota da Luz (provisório)</name>",
        "    <trkseg>",
    ]
    for (lon, lat), ele in zip(coords, elevations):
        lines.append(f'      <trkpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.1f}</ele></trkpt>')
    lines += ["    </trkseg>", "  </trk>", "</gpx>", ""]
    Path(path).write_text("\n".join(lines), encoding="utf-8")


# Pasta do script: o manifesto vem dela e o GPX vai para ela, sem caminho
# vindo de fora.
HERE = Path(__file__).resolve().parent


def main():
    manifest = json.loads((HERE / "rota.json").read_text(encoding="utf-8"))
    points = manifest["stamp_points"]
    lons = [p["lon"] for p in points]
    lats = [p["lat"] for p in points]
    bbox = (min(lons) - MARGIN_DEG, min(lats) - MARGIN_DEG, max(lons) + MARGIN_DEG, max(lats) + MARGIN_DEG)

    roads = load_roads(bbox)
    print(f"{roads.num_rows} vias lidas do Overture {OVERTURE_RELEASE}", file=sys.stderr)
    node_xy, efrom, eto, ecost, egeom, eclass = build_graph(roads)
    n = len(node_xy)
    # Arestas paralelas entre os mesmos nós: o csr_matrix somaria os custos;
    # fica só a mais barata.
    best = {}
    for i, (u, v, c) in enumerate(zip(efrom, eto, ecost)):
        key = (min(u, v), max(u, v))
        if key not in best or c < ecost[best[key]]:
            best[key] = i
    keep = sorted(best.values())
    graph = csr_matrix(([ecost[i] for i in keep], ([efrom[i] for i in keep], [eto[i] for i in keep])), shape=(n, n))
    edge_index = {}
    for i in keep:
        edge_index[(efrom[i], eto[i])] = (i, True)
        edge_index[(eto[i], efrom[i])] = (i, False)

    # Só o maior pedaço conectado da malha: ilhas soltas não levam a lugar
    # nenhum.
    _, labels = connected_components(graph, directed=False)
    main_label = np.bincount(labels).argmax()
    candidates = np.flatnonzero(labels == main_label)

    snapped = []
    for p in points:
        dx = (node_xy[candidates, 0] - p["lon"]) * math.cos(math.radians(p["lat"]))
        dy = node_xy[candidates, 1] - p["lat"]
        j = candidates[np.argmin(dx * dx + dy * dy)]
        dist = float(length_m(np.asarray([[p["lon"], p["lat"]], node_xy[j]]))[0])
        print(f"{p['slug']}: nó a {dist:.0f} m do ponto de carimbo", file=sys.stderr)
        snapped.append(j)

    coords = []
    legs = []
    by_class = {}
    for a, b, pa_, pb in zip(snapped, snapped[1:], points, points[1:]):
        leg = path_coords(shortest_path(graph, a, b), edge_index, egeom, by_class, eclass)
        legs.append((pa_["slug"], pb["slug"], float(length_m(leg).sum())))
        coords.extend(leg if not coords else leg[1:])
    coords = densify(np.asarray(coords))

    elevation = Elevation()
    elevations = smooth(coords, [elevation.at(lon, lat) for lon, lat in coords])

    for a, b, d in legs:
        print(f"{a} → {b}: {d / 1000:.1f} km", file=sys.stderr)
    print(f"total: {length_m(coords).sum() / 1000:.1f} km, {len(coords)} pontos", file=sys.stderr)
    for cls, d in sorted(by_class.items(), key=lambda kv: -kv[1]):
        print(f"  {cls}: {d / 1000:.1f} km", file=sys.stderr)

    # Só o nome do arquivo, para o GPX não sair desta pasta.
    name = Path(manifest["gpx_file"]).name
    if not name.endswith(".gpx"):
        sys.exit(f"gpx_file precisa terminar em .gpx: {name!r}")
    out = HERE / name
    write_gpx(out, coords, elevations)
    print(f"gravado em {out}", file=sys.stderr)


if __name__ == "__main__":
    main()
