# “Tudo bem?”: fluxos aprovados

Os [critérios de parada e de resposta](README.md) valem para a opção A, sem comunicação externa.

## Verificação no aparelho

```mermaid
stateDiagram-v2
    [*] --> Desligada
    Desligada --> Ativa: Adesão nesta caminhada
    state "Verificação local" as Ativa {
        [*] --> Aguardando
        Aguardando --> Observando: Primeira leitura elegível
        Observando --> Observando: Movimento reinicia a referência
        Observando --> Pergunta: Leitura confirma 2 h de parada
        Pergunta --> Descanso: Estou descansando
        Descanso --> Pergunta: Mais 1 h na mesma parada
        Pergunta --> Aguardando: Estou bem ou voltar
        Pergunta --> SOS: Preciso de ajuda
        SOS --> Aguardando: Voltar ao caminho
        Pergunta --> AlertaLocal: Parada confirmada após 15 min sem resposta (A)
        AlertaLocal --> Aguardando: Estou bem ou voltar
        AlertaLocal --> SOS: Preciso de ajuda
        AlertaLocal --> Descanso: Estou descansando
    }
    Ativa --> Pausada: Perda de foco ou sequência interrompida
    Pausada --> Ativa: Condições revalidadas, sem contagem anterior
    Pausada --> Desligada: Fim da adesão
    Ativa --> Desligada: Cancelamento, fim, permissão ou sessão perdida
```

## Sem resposta

```mermaid
sequenceDiagram
    actor P as Peregrino
    participant A as App
    participant G as GPS do mapa
    A->>P: Tudo bem? Prazo de 15 min
    alt Resposta ou interrupção
        A->>A: Cancelar alerta
    else 15 min sem resposta
        A->>A: Aguardar confirmação, sem presumir parada pelo silêncio
        G-->>A: Nova leitura após o prazo
        alt Sequência inválida ou movimento
            A->>A: Cancelar alerta
        else Parada confirmada
            A->>P: Alerta só no aparelho e acesso ao SOS
        end
    end
```
