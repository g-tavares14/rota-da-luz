# 0012. Tokens opacos, não JWT

- **Estado:** aceita
- **Data:** 2026-11-27
- **Vale para:** api/, app/, painel/
- **Origem:** PR #19 (`docs/sessao/`, seção 1)

## Contexto

É preciso revogar uma sessão na hora (celular perdido, alguém que sai da
associação, conta apagada pela LGPD), e o volume é de centenas de peregrinos
por mês.

## Decisão

- Tokens são 32 bytes de `crypto/rand` em base64url, com prefixo do tipo:
  `rdl_at_` (acesso do app), `rdl_rt_` (renovação do app), `rdl_ps_` (sessão
  do painel).
- O banco guarda só o **SHA-256** do token.
- Tokens **nunca** vão para o log, nem em desenvolvimento.
- No app, os tokens ficam no `flutter_secure_storage` (Keychain e Keystore),
  nunca no `shared_preferences`.
- Os detalhes estão em `docs/sessao/README.md`.

## Consequências

- Cada pedido autenticado faz uma busca por índice no PostgreSQL. Se um dia
  isso pesar, um JWT curto de acesso pode entrar por uma decisão nova.

## Como conferir

- Biblioteca de JWT ou `math/rand` para gerar tokens na `api/` contraria esta
  decisão.
- Token, código ou segredo num log, numa mensagem de erro ou em texto no
  banco contraria esta decisão.
- Token guardado no `shared_preferences` contraria esta decisão.
