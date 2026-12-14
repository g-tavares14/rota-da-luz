# Posição periódica: fluxos

Veja o [contrato e os prazos](README.md). Nenhum fluxo abaixo
autoriza coleta sem adesão.

## Escolha e interrupção

```mermaid
stateDiagram-v2
    [*] --> Desligado
    Desligado --> Desligado: Usar o mapa ou pedir SOS
    Desligado --> Ativo: Rota oficial, caminhada ativa, adesão, sessão e GPS
    Ativo --> Ativo: Leitura de até 30 s, intervalo mínimo de 5 min
    Ativo --> Pausado: Sair do primeiro plano
    Pausado --> Ativo: Retornar e revalidar condições
    Ativo --> Desligado: Parar, encerrar, revogar ou sair da conta
    Pausado --> Desligado: Condições não atendidas
```

## Lote e resposta

```mermaid
sequenceDiagram
    actor P as Peregrino
    participant A as App
    participant F as Fila em memória
    participant S as API
    participant B as PostgreSQL
    P->>A: Confirmar compartilhamento nesta caminhada
    A->>A: Validar estado, precisão e intervalo
    A->>F: Substituir pendência da adesão e expirar aos 10 min
    alt Sem rede
        F-->>A: Posição aguardando envio
    else Com rede ou após espera de reconexão
        A->>A: Revalidar autorização e conta da fila
        alt Pode enviar
            A->>S: POST /v1/outbox com a última posição elegível
            S->>B: Gravar itens válidos em lote, sem duplicar
            B-->>S: Resultado por chave
            S-->>A: Resultado por item, na ordem original
            A->>F: Remover posição aceita, repetida ou recusada
        else Não pode enviar
            A->>A: Suspender posições sem bloquear carimbos
        end
    end
    P->>A: Parar mesmo sem rede
    A->>F: Interromper envio e descartar posição
    opt Ainda em primeiro plano com a mesma sessão
        A->>S: POST /v1/walks/{id}/end
        S->>B: Bloquear novas leituras e consultas da adesão
        S-->>A: 204
    end
```

## Acesso e expurgo

```mermaid
sequenceDiagram
    participant A as App
    participant S as API
    participant B as PostgreSQL
    participant P as Plantonista
    A->>S: POST /v1/sos com walk_id opcional da adesão ativa
    S->>B: Vincular somente na criação da ocorrência
    P->>S: Consultar detalhe autenticado
    S->>B: Conferir titular, adesão, responsável e validade
    alt Ocorrência ativa, vínculo e responsável confirmados e posição vigente
        S-->>P: Posição da caminhada separada do SOS, com idade
    else Sem autorização, encerrada ou com 10 min desde a leitura
        S-->>P: Sem posição da caminhada
    end
    S->>B: Limpeza horária das leituras, chaves e vínculos vencidos
```
