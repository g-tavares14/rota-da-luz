# 0017. Antifraude dos carimbos vai para revisão manual

- **Estado:** aceita
- **Data:** 2026-11-19
- **Vale para:** api/, painel/, app/
- **Origem:** whiteboard do projeto (2026-11-19); PR #12

## Contexto

O certificado depende dos carimbos das 9 cidades, coletados por geofence e,
como plano B, por QR. GPS falha e celulares descarregam no caminho.

## Decisão

- A suspeita de fraude vem de sinais combinados (posição, horários, ritmo,
  QR), nunca de um sinal só.
- Caso suspeito vai para revisão manual da associação na página Certificados
  do painel. **Nunca há recusa automática.**

## Consequências

- A API marca o certificado como "para revisar" e guarda os sinais que
  levaram a isso, para a equipe decidir.

## Como conferir

- Código que recusa carimbo ou certificado automaticamente por suspeita
  contraria esta decisão.
