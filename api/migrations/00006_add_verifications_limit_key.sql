-- Chave dos limites de envio, separada do destino.
-- Especificação: docs/verificacao-por-codigo/README.md (seção 3.4)

-- +goose Up
-- O destino em que os limites contam: o e-mail sem o "+sufixo" antes do @
-- (ana+1@email.com conta como ana@email.com); o celular, igual ao destino.
-- As verificações que já existem somem em 24 h e ficam com o próprio destino.
ALTER TABLE verifications ADD COLUMN limit_key text;
UPDATE verifications SET limit_key = destination WHERE limit_key IS NULL;
ALTER TABLE verifications ALTER COLUMN limit_key SET NOT NULL;

-- Limites por destino e busca do último envio. O índice antigo, por
-- destination, não é mais usado por nenhuma consulta.
CREATE INDEX verifications_limit_key_created_at_idx ON verifications (limit_key, created_at DESC);
DROP INDEX verifications_destination_created_at_idx;

-- +goose Down
CREATE INDEX verifications_destination_created_at_idx ON verifications (destination, created_at DESC);
DROP INDEX verifications_limit_key_created_at_idx;
ALTER TABLE verifications DROP COLUMN limit_key;
