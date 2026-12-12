# 0027. Rota provisória até os dados oficiais

- **Estado:** aceita
- **Data:** 2026-12-03
- **Vale para:** api/, app/, painel/
- **Origem:** conversa com o Guilherme (2026-12-03) sobre o F0.2 (#22);
  especificação em [docs/rota](../rota/README.md)

## Contexto

A fase 2 inteira depende do traçado oficial da Rota da Luz (GPX ou KML) e da
lista dos pontos de carimbo com coordenadas, pedidos à associação no F0.2
(#22). Esses arquivos não vão chegar até o fim do projeto. Sem eles, o mapa,
as etapas, a posição na rota, o aviso de fora da rota e os carimbos por
geofence não têm dados para funcionar.

## Decisão

- O projeto segue com uma **rota provisória**: um ponto de carimbo perto do
  centro de cada uma das 9 cidades, na ordem da rota, e um traçado a pé que
  passa por esses pontos, gerado a partir do OpenStreetMap.
- A rota provisória vem com **apoios hipotéticos** (água, comida, pouso,
  saúde, apoio e perigo) em cada cidade e pelo caminho, para as telas e os
  testes terem o que mostrar. Nenhum nome é de estabelecimento real e não há
  telefone.
- Todo dado provisório fica **marcado como provisório** no banco
  (`provisional`) e no pacote offline. O app avisa a pessoa que o traçado e
  os locais são aproximados.
- Os limites que dependem da precisão dos dados ficam mais folgados enquanto
  a rota é provisória: raio dos pontos de carimbo de 300 m (100 m nos
  oficiais) e aviso de fora da rota a 300 m (80 m no oficial).
- **Antes de produção**, os dados provisórios são trocados pelos oficiais,
  seguindo a lista "Antes de produção" da
  [especificação da rota](../rota/README.md#24-antes-de-produção). A API em
  produção registra um aviso no log ao subir enquanto a rota for provisória.

## Consequências

- A fase 2 e as seguintes andam sem esperar a associação.
- Trocar para os dados oficiais é rodar o `import-route` com o arquivo novo
  e conferir os pontos no painel, sem mudar código.
- Carimbos dados com a rota provisória podem cair fora do raio quando os
  pontos oficiais entrarem. Por isso o piloto com peregrinos (F8.7) precisa
  da rota oficial, ou de deixar claro aos participantes que os carimbos são
  de teste.
- Os apoios hipotéticos de saúde podem levar alguém a um lugar que não
  existe. Por isso dizem para ligar para o 192 e são os primeiros a sair
  antes de produção.
- O traçado provisório vem do OpenStreetMap e exige a atribuição
  "© colaboradores do OpenStreetMap" enquanto estiver em uso.

## Como conferir

- Dado de rota, etapa, ponto de carimbo ou apoio gravado sem dizer se é
  provisório contraria esta decisão.
- Valor de raio ou de distância de fora da rota fixo no código do app, em vez
  de vir do pacote, contraria esta decisão.
- Deploy de produção com `routes.provisional = true` sem decisão nova
  contraria esta decisão.
