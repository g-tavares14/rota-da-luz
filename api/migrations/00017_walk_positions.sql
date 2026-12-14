-- +goose Up
-- No máximo uma coordenada por conta. As chaves técnicas abaixo só vivem
-- durante a janela de repetição e até a próxima limpeza horária.
CREATE TABLE walk_positions (
    account_id uuid PRIMARY KEY REFERENCES accounts ON DELETE CASCADE,
    walk_id uuid NOT NULL,
    recorded_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL,
    position geography(Point,4326) NOT NULL,
    accuracy_m double precision NOT NULL CHECK (accuracy_m > 0)
);
CREATE INDEX walk_positions_retention ON walk_positions(recorded_at);

CREATE TABLE walk_receipts (
    id uuid PRIMARY KEY,
    account_id uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
    expires_at timestamptz NOT NULL
);
CREATE INDEX walk_receipts_retention ON walk_receipts(expires_at);
CREATE INDEX walk_receipts_owner ON walk_receipts(account_id);

-- Pode chegar antes da primeira posição. Sem dados de trajeto.
CREATE TABLE walk_ends (
    account_id uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
    walk_id uuid NOT NULL,
    ended_at timestamptz NOT NULL,
    PRIMARY KEY(account_id,walk_id)
);
CREATE INDEX walk_ends_retention ON walk_ends(ended_at);

-- Somente com autorização nesta caminhada no instante de abrir o SOS.
ALTER TABLE incidents ADD COLUMN walk_id uuid;
CREATE INDEX incidents_walk_cleanup ON incidents(received_at) WHERE walk_id IS NOT NULL;

-- +goose Down
ALTER TABLE incidents DROP COLUMN walk_id;
DROP TABLE walk_ends;
DROP TABLE walk_receipts;
DROP TABLE walk_positions;
