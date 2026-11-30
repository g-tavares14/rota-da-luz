-- Par tirado do lugar pelo pedido repetido da renovação.
-- Especificação: docs/sessao/README.md (seção 3.2); decisão 0020

-- +goose Up
-- O token de renovação que um pedido repetido com o anterior trocou. Se ele
-- voltar, duas pontas tinham o anterior, e a sessão é revogada.
ALTER TABLE sessions ADD COLUMN orphaned_refresh_hash bytea
    CHECK (length(orphaned_refresh_hash) = 32);

-- Renovação pelo par tirado do lugar.
CREATE UNIQUE INDEX sessions_orphaned_refresh_hash_idx ON sessions (orphaned_refresh_hash)
    WHERE orphaned_refresh_hash IS NOT NULL;

-- +goose Down
DROP INDEX sessions_orphaned_refresh_hash_idx;
ALTER TABLE sessions DROP COLUMN orphaned_refresh_hash;
