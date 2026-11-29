-- Último uso da conta, para apagar as que ficam 2 anos paradas (LGPD).
-- Especificação: docs/cadastro/README.md (seções 5 e 6)

-- +goose Up
-- Muda na confirmação do código e na renovação da sessão. As contas que já
-- existem contam como usadas agora. Sem índice: a limpeza roda uma vez por
-- hora, e o índice teria que mudar a cada renovação.
ALTER TABLE accounts ADD COLUMN last_seen_at timestamptz NOT NULL DEFAULT now();

-- +goose Down
ALTER TABLE accounts DROP COLUMN last_seen_at;
