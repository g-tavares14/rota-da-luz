# Posição periódica: fluxos propostos

Veja o [contrato e as perguntas em aberto](README.md). Nenhum fluxo abaixo
autoriza coleta sem adesão.

## Escolha e interrupção

```mermaid
stateDiagram-v2
    [*] --> Desligado
    Desligado --> Desligado: Usar o mapa ou pedir SOS
    Desligado --> Ativo: Caminhada ativa, adesão, sessão e GPS
    Ativo --> Ativo: Amostra válida no intervalo aprovado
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
    participant F as Fila SQLite
    participant S as API
    participant B as PostgreSQL
    P->>A: Confirmar compartilhamento nesta caminhada
    A->>A: Validar estado, precisão e intervalo
    A->>F: Guardar leitura com UUID v7 da conta
    alt Sem rede
        F-->>A: Posição aguardando envio
    else Com rede ou após espera de reconexão
        A->>A: Revalidar autorização e conta da fila
        alt Pode enviar
            A->>S: POST /v1/outbox com carimbos e posições elegíveis
            S->>B: Gravar itens válidos em lote, sem duplicar
            B-->>S: Resultado por chave
            S-->>A: Resultado por item, na ordem original
            A->>F: Remover aceitos e duplicados, marcar recusados
        else Não pode enviar
            A->>A: Suspender posições sem bloquear carimbos
        end
    end
    P->>A: Parar mesmo sem rede
    A->>A: Interromper coleta e novos envios de posição
```

Uma resposta perdida permite repetir uma chave, mas somente enquanto a
posição continuar elegível para envio. A política de pendências e a limpeza
após a chegada (#72) dependem das decisões registradas na especificação.
