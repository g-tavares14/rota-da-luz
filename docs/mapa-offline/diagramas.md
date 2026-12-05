# Diagramas do mapa offline

Complementa a [especificação](README.md). Diagramas em Mermaid: o GitHub
mostra direto na página.

## 1. Geração do arquivo

```mermaid
flowchart LR
  M[rota.json + GPX] --> C[corredor 2 km<br/>contexto 15 km]
  O[(Overture no S3<br/>vias, água, uso do solo,<br/>prédios, lugares)] --> R[recorte por área<br/>e zoom mínimo mz]
  C --> R
  R --> G[GeoJSON por camada]
  G --> T[tippecanoe<br/>zoom 8 a 15]
  T --> P[rota-da-luz.pmtiles<br/>~10 MB]
  P --> A[servidor da API<br/>ROUTE_TILES_FILE]
```

## 2. Sequência: o app baixa o mapa

```mermaid
sequenceDiagram
  autonumber
  participant App as App
  participant API as API
  participant F as Arquivo PMTiles

  Note over API,F: ao subir: confere o cabeçalho, calcula SHA-256 e tamanho
  App->>API: GET /v1/route/package
  API-->>App: 200, pacote com map.sha256 = 97a2…
  alt app já tem o mapa 97a2…
    App->>App: nada a baixar
  else mapa novo ou nenhum
    App->>API: GET /v1/route/map
    API->>F: lê
    API-->>App: 200, ETag "97a2e4cdafc4e527" (o sinal cai no meio)
    App->>API: GET /v1/route/map, Range: bytes=4000000-, If-Range: "97a2e4cdafc4e527"
    API-->>App: 206, o resto do arquivo
    App->>App: confere SHA-256 e tamanho, troca o arquivo de uma vez
  end
```

## 3. Classes

```mermaid
classDiagram
  class Map {
    <<internal/routemap>>
    Path string
    Bytes int64
    SHA256 string
    MinZoom int
    MaxZoom int
    Attribution string
    Open(path) Map
  }
  class PackageMap {
    URL string
    Bytes int64
    SHA256 string
    MinZoom int
    MaxZoom int
    Attribution string
  }
  class Packages {
    Current(ctx) BuiltPackage
  }
  Map --> PackageMap : Info()
  Packages --> PackageMap : entra em todo pacote
  Handler --> Map : GET /v1/route/map (ServeContent)
```
