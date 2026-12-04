# Modelo da rota: diagramas UML

Diagramas da [especificação](README.md), em Mermaid (o GitHub desenha na
própria página). Tabelas e colunas em inglês, como na `api/`.

1. [Tabelas](#1-tabelas)
2. [A linha e o metro na rota](#2-a-linha-e-o-metro-na-rota)
3. [Sequência: importar a rota](#3-sequência-importar-a-rota)
4. [Sequência: o app usa o pacote](#4-sequência-o-app-usa-o-pacote)

## 1. Tabelas

```mermaid
erDiagram
  routes ||--|{ stages : "dividida em"
  routes ||--|{ stamp_points : "tem"
  routes ||--o{ pois : "tem"
  stamp_points ||--o{ stamps : "recebe (F4.4)"

  routes {
    smallint id PK
    text slug UK "rota-da-luz"
    text name
    geography geog "LineStringZ 4326, altitude no Z"
    integer length_m "ST_Length"
    smallint off_route_m "30 a 1000"
    boolean provisional
    text source_file
    text source_sha256
    integer version "soma 1 a cada mudança"
    timestamptz updated_at
  }

  stages {
    smallint route_id PK, FK
    smallint number PK
    text start_town
    text end_town
    integer start_m
    integer end_m "maior que start_m"
    smallint ascent_m
    smallint min_alt_m
    smallint max_alt_m
    text note "nulo, até 200"
  }

  stamp_points {
    uuid id PK
    smallint route_id FK
    text slug UK "único na rota"
    text town
    text name
    text seal_label "nulo"
    geography geog "Point 4326"
    smallint radius_m "30 a 1000"
    integer route_m
    boolean is_final "no máximo um por rota"
    boolean provisional
    timestamptz updated_at
  }

  pois {
    uuid id PK
    smallint route_id FK
    text kind "water food lodging support hazard health"
    text name
    text description "nulo"
    text phone "nulo, E.164"
    geography geog "Point 4326"
    integer route_m
    boolean provisional
    timestamptz updated_at
  }

  stamps {
    uuid id PK "fora deste escopo"
    uuid stamp_point_id FK
  }
```

Índices: `stamp_points (route_id, route_m)` e `pois (route_id, route_m)`.

## 2. A linha e o metro na rota

Etapas, pontos de carimbo e apoios se localizam pelo metro na rota. Os
valores abaixo são ilustrativos; os reais saem do `import-route`.

```mermaid
flowchart LR
  subgraph linha["routes.geog — de 0 a length_m"]
    direction LR
    M["mogi-das-cruzes<br/>route_m 0"] --> G["guararema"]
    G --> SB["santa-branca"]
    SB --> P["paraibuna<br/>route_m 87000"]
    P --> A1(["água<br/>route_m 102800"])
    A1 --> R["redencao-da-serra<br/>route_m 114000"]
    R --> T["taubate"]
    T --> PI["pindamonhangaba"]
    PI --> RO["roseira"]
    RO --> AP["aparecida (is_final)<br/>route_m length_m"]
  end

  E4["etapa 4<br/>start_m 87000<br/>end_m 114000"] -. intervalo .- P
  E4 -. intervalo .- R
  E7["etapa 7<br/>Pindamonhangaba → Aparecida"] -. passa por .- RO
```

## 3. Sequência: importar a rota

```mermaid
sequenceDiagram
  autonumber
  participant Op as Quem opera
  participant I as cmd/import-route
  participant DB as PostgreSQL + PostGIS

  Op->>I: GPX (linha e pontos) + lista de etapas
  I->>I: lê os pontos e confere a altitude
  I->>DB: BEGIN
  I->>DB: SHA-256 igual ao source_sha256?
  alt mesmo arquivo
    I->>DB: ROLLBACK
    I-->>Op: nada mudou
  else arquivo novo
    I->>DB: linha simplificada a 2 m em routes.geog, length_m = ST_Length
    opt primeira carga
      I->>DB: INSERT stamp_points do arquivo
    end
    I->>DB: route_m de cada ponto e apoio (ST_LineLocatePoint)
    alt algum ponto a mais de 500 m da linha
      I->>DB: ROLLBACK
      I-->>Op: erro com os slugs dos pontos longe
    else todos perto
      I->>DB: etapas: start_m, end_m, altitude a cada 100 m
      I->>DB: confere que as etapas cobrem 0 a length_m
      I->>DB: version = version + 1, updated_at = now()
      I->>DB: COMMIT
      I-->>Op: versão nova, km por etapa
    end
  end
```

## 4. Sequência: o app usa o pacote

```mermaid
sequenceDiagram
  autonumber
  participant App as App
  participant L as Banco local (SQLite)
  participant API as API: GET /v1/route/package
  participant DB as PostgreSQL

  App->>API: If-None-Match: W/"rota-da-luz-v11-0b5e2d7c41aa"
  API->>DB: routes.version
  alt versão igual
    API-->>App: 304
  else versão nova
    API->>DB: rota, etapas, pontos e apoios em ordem de route_m
    API-->>App: 200, ETag W/"rota-da-luz-v12-3f9a1c2b7d4e", pacote com gzip
    App->>L: troca o pacote numa transação
  end
  Note over App,L: na caminhada, sem internet
  App->>L: linha, etapas, pontos
  App->>App: GeometriaDaRota(linha), posição do GPS → metrosFeitos
  App->>App: etapa de hoje, próximo ponto, fora da rota (off_route_m)
```
