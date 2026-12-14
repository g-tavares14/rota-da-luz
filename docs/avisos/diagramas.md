# Avisos por etapa: diagramas

Parte da [especificação de F6.8](README.md). Todos os dados dos exemplos
são fictícios.

## Publicar e consultar

```mermaid
sequenceDiagram
    actor Equipe
    participant Painel
    participant API
    participant Banco as PostgreSQL
    participant App
    participant Local as SQLite
    Equipe->>Painel: Abre Avisos
    Painel->>API: GET /v1/panel/notices (cookie)
    API->>Banco: Lê etapas e avisos ativos
    Banco-->>API: Versão, etapas e avisos
    API-->>Painel: 200
    Equipe->>Painel: Confere etapas, texto e prazo; publica
    Painel->>API: POST /v1/panel/notices (cookie, origem, UUID)
    API->>Banco: Confere repetição, versão, etapas e prazo em transação
    alt Novo pedido válido
        Banco-->>API: Grava uma vez
        API-->>Painel: 201 (id, active)
    else Mesmo pedido
        Banco-->>API: Estado atual, sem reabrir
        API-->>Painel: 200 (id, active)
    else Versão divergente ou UUID com dados diferentes
        API-->>Painel: 409, conferir antes de publicar
    end
    App->>Local: Lê última cópia e oculta vencidos
    App->>API: GET /v1/route/notices (sem posição ou sessão)
    alt Consulta válida
        API->>Banco: Lê a lista ativa; não altera a versão do pacote
        Banco-->>API: Etapas e avisos públicos
        API-->>App: 200, inclusive lista vazia
        App->>Local: Substitui a cópia em uma transação
        App->>App: Filtra a etapa no próprio aparelho
    else Sem rede ou falha
        App->>App: Mostra último horário, sem apagar cópia válida
    end
```

## Ciclo de vida no servidor

```mermaid
stateDiagram-v2
    [*] --> Ativo: publicação aceita
    Ativo --> Encerrado: ação da equipe ou mudança de etapa
    Ativo --> Vencido: prazo atingido
    Encerrado --> Removido: fim da retenção
    Vencido --> Removido: fim da retenção
    Removido --> [*]
```

O celular não recebe um encerramento em tempo real. O primeiro retrato
válido seguinte substitui a lista anterior; o vencimento local não depende
de conseguir essa resposta.
