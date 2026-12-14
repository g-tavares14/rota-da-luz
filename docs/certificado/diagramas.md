# Pedido, revisão e verificação do certificado

[Especificação proposta](README.md). As chamadas abaixo descrevem a fase 7,
não rotas já disponíveis.

## Da chegada até a emissão

```mermaid
sequenceDiagram
    actor P as Peregrino
    participant App
    participant Fila as SQLite privado
    participant API
    participant BD as PostgreSQL
    actor Equipe as Associação
    P->>App: Pedir certificado na chegada
    App->>Fila: Gravar pedido e evento na mesma transação
    App-->>P: Guardado no celular
    loop Enquanto não receber confirmação e houver conexão
        Fila->>API: POST /v1/outbox com o mesmo UUID
        API->>BD: Registrar pedido da conta sem duplicar
        BD-->>API: Novo ou repetido
        API-->>App: Resultado por item
        App->>Fila: Confirmar recebimento e retirar item aceito ou repetido
    end
    API->>BD: Avaliar cidades oficiais, chegada e revisões
    alt Todas as passagens oficiais, sem pendência nem suspeita
        API->>BD: Aprovar automaticamente
    else Evidência incompleta ou suspeita combinada
        API->>BD: Registrar motivos e encaminhar para revisão
        Equipe->>API: Consultar pedido no painel
        opt Carimbo sincronizado com atraso
            API->>BD: Reavaliar sem substituir decisão humana
        end
        opt Revisão manual necessária
            Equipe->>API: Decidir com motivo
            API->>BD: Revalidar e gravar primeira decisão, autor e hora
        end
    end
    opt Pedido aprovado
        API->>API: Gerar PDF com o código reservado e QR
        API->>BD: Confirmar emissão só com PDF disponível
    end
    App->>API: Consultar estado do pedido da conta
    API-->>App: Situação atual
```

## Download e conferência são caminhos distintos

```mermaid
sequenceDiagram
    actor P as Titular
    participant App
    participant API
    actor V as Pessoa com o código
    P->>App: Abrir certificado emitido
    App->>API: GET /v1/certificates/{id}/pdf com sessão
    API-->>App: PDF da própria conta
    App->>App: Validar e guardar em área privada
    App-->>P: Abrir inclusive sem rede
    opt Compartilhamento iniciado pelo titular
        P->>V: Mostrar ou compartilhar o PDF
    end
    V->>API: GET /v/{code} sem login
    alt Código emitido e disponível
        API-->>V: 200, confirmação, emissor e data
    else Inexistente, inválido ou indisponível
        API-->>V: 404, certificado não encontrado
    end
```
