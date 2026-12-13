-- +goose Up
-- A conta e o identificador do aparelho formam a chave de repetição.
CREATE TABLE incidents (
    id uuid PRIMARY KEY,
    account_id uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
    recorded_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','acknowledged','closed')),
    contact_status text NOT NULL CHECK (contact_status IN
        ('no_contact','pending','failed','simulated','accepted','delivered')),
    battery_pct smallint CHECK (battery_pct BETWEEN 0 AND 100),
    position geography(Point,4326),
    accuracy_m double precision CHECK (accuracy_m > 0),
    position_at timestamptz,
    closed_at timestamptz,
    CHECK ((status = 'closed') = (closed_at IS NOT NULL)),
    CHECK (num_nonnulls(position,accuracy_m,position_at) IN (0,3))
);
CREATE INDEX incidents_account ON incidents(account_id);
CREATE INDEX incidents_active ON incidents(received_at) WHERE closed_at IS NULL;
CREATE INDEX incidents_retention ON incidents(closed_at) WHERE closed_at IS NOT NULL;

-- +goose Down
DROP TABLE incidents;
