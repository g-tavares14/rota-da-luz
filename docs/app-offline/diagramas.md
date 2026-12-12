# Atualização do aparelho

```mermaid
sequenceDiagram
  participant App
  participant Banco as SQLite
  participant API
  App->>Banco: Ler pacote e ETag
  App->>API: GET /v1/route/package com ETag se disponível
  alt 304
    App->>App: Manter versão
  else 200 e conteúdo válido
    opt Mapa novo
      App->>API: GET /v1/route/map com Range e If-Range na retomada
      App->>App: Validar arquivo temporário e renomear
    end
    App->>Banco: Transação com pacote, mapa e ETag
  else Falha
    App->>App: Preservar versão anterior e oferecer nova tentativa
  end
```

```mermaid
stateDiagram-v2
  [*] --> Consulta
  Consulta --> GPS: permissão durante uso e serviço ativo
  GPS --> Desvio: duas leituras fora com margem
  Desvio --> GPS: retorno confirmado
  GPS --> Consulta: pausa ou recusa
  Desvio --> Consulta: pausa ou recusa
```
