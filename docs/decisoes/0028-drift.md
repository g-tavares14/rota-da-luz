# 0028. Drift para o pacote offline

- **Estado:** proposta
- **Data:** 2026-12-11
- **Vale para:** app/
- **Origem:** F3.1 (#39) e [especificação](../app-offline/README.md)

## Contexto

O pacote público muda por inteiro. A fila contém dados privados de cada conta e precisa sobreviver à atualização do pacote.

## Decisão

Usar Drift sobre SQLite com SQL explícito e migrações versionadas para o pacote. Guardar a linha e as listas ordenadas do formato 3 em uma única linha JSON junto ao ETag. O mapa é um arquivo separado identificado pelo SHA-256. Manter a fila no banco atual.

## Consequências

Uma transação substitui todas as listas. O app lê o pacote inteiro em memória, custo aceitável para uma rota. Drift acrescenta uma dependência e dispensa geração de código neste esquema.

## Como conferir

Reabrir o banco depois de gravar, testar atualização interrompida e verificar que os itens da fila continuam disponíveis.
