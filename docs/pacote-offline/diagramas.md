# Diagramas do pacote offline

Complementa a [especificação](README.md). Diagramas em Mermaid: o GitHub
mostra direto na página.

## 1. Sequência: o app pede o pacote

```mermaid
sequenceDiagram
  autonumber
  participant App as App
  participant API as API: GET /v1/route/package
  participant C as Cache da instância
  participant DB as PostgreSQL

  App->>API: Accept-Encoding: gzip, If-None-Match: W/"rota-da-luz-v11-0b5e2d7c41aa"
  API->>DB: SELECT version FROM routes WHERE slug = 'rota-da-luz'
  alt rota não existe
    API-->>App: 404 route_not_found
  else rota existe (versão 12)
    API->>C: tem o pacote da versão 12?
    opt não tem
      API->>DB: rota, etapas, pontos e apoios (REPEATABLE READ, só leitura)
      API->>API: JSON, polyline6 da linha, gzip
      API->>C: guarda JSON e gzip da versão 12
    end
    alt If-None-Match bate com W/"rota-da-luz-v12-3f9a1c2b7d4e"
      API-->>App: 304, ETag, sem corpo
    else não bate
      API-->>App: 200, ETag W/"rota-da-luz-v12-3f9a1c2b7d4e", Content-Encoding: gzip
      App->>App: grava pacote e ETag no banco local (F3.1)
    end
  end
```

## 2. Estados do cache numa instância

```mermaid
stateDiagram-v2
  [*] --> Vazio: a API sobe
  Vazio --> Montando: primeiro pedido
  Montando --> Pronto: pacote da versão N guardado
  Montando --> Vazio: erro do banco (500, tenta no próximo pedido)
  Pronto --> Pronto: pedido com a mesma versão N
  Pronto --> Montando: banco com versão diferente de N
```

## 3. Classes

```mermaid
classDiagram
  class PackageStore {
    <<interface>>
    PackageVersion(ctx, slug) int
    Package(ctx, slug) Package
  }
  class Packages {
    store PackageStore
    slug string
    emergency Content
    Current(ctx) BuiltPackage
  }
  class Content {
    <<internal/emergency>>
    Numbers []Number
    FirstAid []Topic
    Load() Content
  }
  class BuiltPackage {
    Version int
    ETag string
    JSON []byte
    Gzip []byte
  }
  class Package {
    Format int
    Route PackageRoute
    Stages []PackageStage
    StampPoints []PackageStampPoint
    POIs []PackagePOI
    EmergencyNumbers []Number
    FirstAid []Topic
  }
  PackageStore <|.. Routes : internal/postgres
  Packages --> PackageStore
  Packages --> Content : content.json embutido
  Packages --> BuiltPackage : guarda o último
  PackageStore --> Package
  Handler --> Packages : GET /v1/route/package
```
