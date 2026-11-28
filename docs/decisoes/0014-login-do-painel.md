# 0014. Login do painel com senha e código por SMS

- **Estado:** aceita
- **Data:** 2026-11-27
- **Vale para:** api/, painel/
- **Origem:** PR #19 (`docs/sessao/`, seção 4)

## Contexto

O painel mostra dados pessoais e posição dos peregrinos e libera
certificados, e fica aberto o dia todo no computador da associação.

## Decisão

- Senha com **Argon2id** (19 MiB, 2 passadas, 1 linha, formato PHC), mínimo
  de 12 caracteres; depois dela, código por SMS para o celular cadastrado.
- A verificação `panel_login` só nasce pelas rotas do painel, depois da
  senha certa.
- Sessão num cookie `HttpOnly`, `Secure`, `SameSite=Strict`, prefixo
  `__Host-`; 8 h sem uso ou 12 h no máximo. O JavaScript do painel nunca vê o
  token.
- Pedidos que mudam algo conferem o `Origin` (`PANEL_ORIGIN`) e só aceitam
  JSON.
- 5 senhas erradas por e-mail em 15 min; 20 por IP por hora. E-mail
  inexistente e senha errada dão a mesma resposta.

## Consequências

- No computador, o Vite repassa `/v1` para a API, sem CORS.

## Como conferir

- `bcrypt` na `api/` para a senha contraria esta decisão.
- Token do painel em `localStorage`, `sessionStorage` ou acessível ao
  JavaScript contraria esta decisão.
