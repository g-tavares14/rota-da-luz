# Migrações do banco

Arquivos SQL no formato do [goose](https://github.com/pressly/goose): cada um
tem uma parte `-- +goose Up` e uma `-- +goose Down`, e o número na frente do
nome dá a ordem (`00001_`, `00002_`...).

A API aplica as migrações que faltam ao subir (`internal/postgres/migrate.go`),
com uma trava no PostgreSQL para duas instâncias não migrarem ao mesmo tempo.
Os arquivos vão embutidos no binário (`embed.go`), então não precisa copiar a
pasta para o servidor.

Para criar uma migração nova, copie o formato da última e aumente o número.
Nunca edite uma migração que já foi para a `main`: crie outra.

| Migração                                       | O que faz                                           |
| ---------------------------------------------- | --------------------------------------------------- |
| `00001_create_verifications.sql`               | tabela dos códigos por SMS/e-mail                   |
| `00002_create_accounts_sessions.sql`           | contas do app e sessões                             |
| `00003_add_sessions_access_used_at.sql`        | primeiro uso do token de acesso                     |
| `00004_create_profiles.sql`                    | perfil do peregrino (cadastro)                      |
| `00005_add_accounts_last_seen_at.sql`          | último uso da conta                                 |
| `00006_add_verifications_limit_key.sql`        | chave dos limites de envio sem `+sufixo` do e-mail  |
| `00007_add_sessions_orphaned_refresh_hash.sql` | par tirado do lugar na renovação repetida           |
| `00008_add_scale_indexes.sql`                  | índices do orçamento de SMS e da limpeza de sessões |
| `00009_create_route.sql`                       | PostGIS e a rota: linha, etapas, carimbos e apoios  |
| `00010_create_stamps.sql`                      | Carimbos por conta e ponto, com revisão manual |
| `00011_panel.sql` | Equipe, sessões do painel e histórico de entrada |
| `00012_stamp_reviews.sql` | Decisões de revisão de carimbos |
| `00013_incidents.sql` | Ocorrências de SOS e última posição |
