# 0011. Envio dos códigos no MVP

- **Estado:** aceita
- **Data:** 2026-11-25
- **Vale para:** api/
- **Origem:** PR #14 (`docs/verificacao-por-codigo/`, seção 4)

## Contexto

O MVP precisa rodar no computador, sem conta paga de SMS, e trocar de
provedor depois sem reescrever a verificação.

## Decisão

- E-mail com **go-mail** por SMTP; no computador, o **Mailpit** (não o
  MailHog, parado desde 2020).
- SMS atrás de uma interface. No computador, um enviador falso escreve no log
  e no Mailpit (`SMS_PROVIDER=mailpit` ou `console`). Em produção, Zenvia
  (primeira opção) ou Twilio SMS.
- **Sem Twilio Verify:** o código é gerado e conferido pela própria API.
- Em `production`, a API recusa o SMS falso e uma `CODE_SECRET` fraca.

## Consequências

- Trocar de provedor de SMS é escrever um enviador novo, sem mexer nas regras
  do código.

## Como conferir

- Uso do Twilio Verify (`github.com/twilio/twilio-go/rest/verify`)
  contraria esta decisão.
- Provedor de SMS chamado direto do serviço de verificação, sem a interface,
  contraria esta decisão.
