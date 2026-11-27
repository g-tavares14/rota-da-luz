# 0007. O app funciona sem internet

- **Estado:** aceita
- **Data:** 2026-11-19
- **Vale para:** app/, api/
- **Origem:** requisitos da v1 dados pelo Guilherme (2026-11-19)

## Contexto

Boa parte da rota, entre Mogi das Cruzes e Aparecida, não tem sinal de
celular.

## Decisão

- Tudo o que o peregrino precisa na caminhada funciona sem internet: mapa,
  etapas, primeiros socorros, números de emergência e o passaporte.
- O que precisa chegar à associação (carimbos, posição, SOS) entra numa fila
  local (outbox) e sai quando a rede volta, sem a pessoa fazer nada.
- Fontes, ícones e o pacote offline vão embutidos no app ou baixados antes
  da caminhada; nada depende de CDN.
- Falha de rede nunca apaga dados locais nem tira a pessoa da conta (decisão
  0013).

## Consequências

- Toda chamada à API no app precisa de um caminho para "sem rede": guardar e
  tentar de novo, não mostrar erro e desistir.
- A API precisa aceitar envios atrasados e repetidos sem duplicar (ex.: o
  mesmo carimbo enviado duas vezes).

## Como conferir

- Tela ou fluxo do app que bloqueia a caminhada sem internet contraria esta
  decisão.
- Fonte, imagem ou script carregado da internet em tempo de execução
  contraria esta decisão.
