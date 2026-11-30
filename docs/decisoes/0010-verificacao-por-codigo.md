# 0010. Entrar com código por SMS ou e-mail

- **Estado:** substituída por 0023
- **Data:** 2026-11-25
- **Vale para:** api/, app/
- **Origem:** PR #14 (`docs/verificacao-por-codigo/`), implementada nos PRs #18 e #20

## Contexto

O peregrino não deve precisar lembrar senha. Entrar é provar que é dono do
celular ou do e-mail.

## Decisão

- Código de **6 números** gerado com `crypto/rand`, válido por **10 minutos**
  pelo relógio do PostgreSQL, **5 tentativas**, reenvio depois de **60 s**
  gera um código novo e anula o anterior.
- Limites: 5 códigos por destino por hora e 10 por dia; 20 por IP por hora
  (IPv6 pela rede /64).
- O banco guarda só o **HMAC-SHA256** do código (chave `CODE_SECRET`), nunca
  o código.
- Celular só do Brasil, em E.164, com DDD da lista da Anatel. E-mail em
  minúsculas.
- A rota só aceita `Content-Type: application/json`.
- Os detalhes estão em `docs/verificacao-por-codigo/README.md`.

## Consequências

- Mudar prazo, tentativas ou limites é mudar esta decisão e a especificação.

## Como conferir

- `math/rand` para gerar o código, ou `bcrypt`/SHA-256 puro para guardá-lo,
  contraria esta decisão.
- Código ou token em texto no banco ou no log contraria esta decisão.
- Prazo ou limite diferente dos acima, sem mudar a especificação, contraria
  esta decisão.
