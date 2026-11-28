# 0013. Falta de internet nunca tira o peregrino da conta

- **Estado:** aceita
- **Data:** 2026-11-27
- **Vale para:** app/, api/
- **Origem:** PR #19 (`docs/sessao/`, seções 3.2 e 3.4), implementada no PR #88

## Contexto

O peregrino passa horas sem sinal. Se a resposta de uma renovação se perde,
o app fica só com o token antigo.

## Decisão

- Só uma resposta da API dizendo que a sessão acabou (`401` na renovação:
  `session_expired`, `session_revoked`, `invalid_refresh_token`) tira a
  pessoa da conta. Sem rede, tempo esgotado ou `5xx`: guarda os tokens e
  tenta depois.
- Acesso de 1 hora; renovação com 90 dias sem uso e 1 ano no máximo, trocada
  a cada uso.
- O token de renovação anterior ainda renova enquanto o par novo não foi
  usado, a qualquer hora, e nos 2 minutos da troca. Depois disso, com o par
  novo já usado, o reuso revoga a sessão (`refresh_reuse`).
- Falha do banco nas rotas protegidas responde `500`, nunca `401`.
- O app grava o par novo antes de usar o token de acesso dele.
- Sair funciona offline: o app apaga os tokens mesmo se o pedido falhar.

## Consequências

- Quem roubar o token anterior e usar antes do app consegue um par. É uma
  troca consciente, descrita na especificação.

## Como conferir

- Código que responde `401` por erro interno, ou que apaga os tokens no app
  por falha de rede, contraria esta decisão.
- Prazo de folga ou de validade diferente dos acima, sem mudar a
  especificação, contraria esta decisão.
