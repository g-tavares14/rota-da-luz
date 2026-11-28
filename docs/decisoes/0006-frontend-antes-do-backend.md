# 0006. Telas primeiro, só visuais; depois o backend

- **Estado:** aceita
- **Data:** 2026-11-24
- **Vale para:** app/, painel/, api/
- **Origem:** pedido do Guilherme (2026-11-23 e 2026-11-24)

## Contexto

O design das 31 telas ficou pronto antes de qualquer código. Fazer as telas
primeiro deixa a associação ver o app cedo e mostra o que a API precisa
oferecer.

## Decisão

- Todas as telas do app e do painel entram primeiro **só visuais**, com dados
  de exemplo (`app/lib/dados/`, `painel/src/dados/`). Botões que ainda não
  fazem nada dizem isso na tela.
- O backend começa depois de todo o frontend.
- PRs de telas só visuais podem entrar pelo merge automático com o CI verde.

## Consequências

- Até a ligação com a API, os dados de exemplo ficam separados das telas,
  para serem trocados sem mexer no layout.

## Como conferir

- Tela que finge ter feito algo real (ex.: "Alerta enviado" que parece
  verdadeiro sem envio) sem avisar que é provisório contraria esta decisão.
