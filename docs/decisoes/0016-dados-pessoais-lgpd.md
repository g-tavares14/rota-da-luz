# 0016. Dados pessoais: guardar pouco e apagar cedo (LGPD)

- **Estado:** aceita
- **Data:** 2026-11-25
- **Vale para:** api/, app/
- **Origem:** PRs #14, #15 e #19

## Contexto

O app lida com celular, e-mail, documento, contato de emergência e posição
dos peregrinos.

## Decisão

- Uma tarefa da API apaga a cada hora: verificações com mais de 24 h,
  sessões vencidas ou revogadas há mais de 30 dias e tentativas de login do
  painel com mais de 90 dias.
- Apagar uma conta revoga as sessões dela na mesma transação.
- Dados pessoais (celular, e-mail, tokens, códigos) não vão para o log. O
  destino aparece mascarado quando precisa aparecer.
- No Android, `allowBackup="false"`: os dados locais não vão para o backup.

## Consequências

- Celular novo não restaura login nem dados locais; a pessoa entra de novo
  com o código.

## Como conferir

- Tabela nova com dado pessoal sem prazo de limpeza contraria esta decisão.
- Log com celular, e-mail, documento ou posição em texto contraria esta
  decisão.
