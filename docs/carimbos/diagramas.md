# Passagem e sincronização

```mermaid
sequenceDiagram
  participant P as Peregrino
  participant App
  participant Banco as SQLite privado
  participant API
  participant Painel
  P->>App: Entrar no raio ou ler QR
  App->>App: Conferir evidência e conta ativa
  App->>Banco: Gravar carimbo e item da fila em transação
  Banco-->>App: Registro confirmado
  App-->>P: Guardado no celular
  App->>API: Lote autenticado quando houver rede
  API->>API: Validar, deduplicar e avaliar sinais
  API-->>App: Resultado por item
  alt Aceito ou repetido
    App->>Banco: Marcar enviado e retirar da fila
  else Rejeição definitiva
    App->>Banco: Guardar motivo
  else Falha passageira
    App->>Banco: Programar nova tentativa
  end
  opt Conjunto de sinais suspeitos
    API->>Painel: Encaminhar certificado para revisão
  end
```
