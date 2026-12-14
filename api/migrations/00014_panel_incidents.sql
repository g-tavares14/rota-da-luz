-- +goose Up
-- Atribuição e motivo acompanham o incidente na mesma retenção de 30 dias.
ALTER TABLE incidents
    ADD COLUMN acknowledged_by uuid REFERENCES panel_users,
    ADD COLUMN acknowledged_at timestamptz,
    ADD COLUMN closed_by uuid REFERENCES panel_users,
    ADD COLUMN close_reason text CHECK (char_length(btrim(close_reason)) BETWEEN 1 AND 500),
    ADD CONSTRAINT incident_acceptance_pair CHECK ((acknowledged_by IS NULL) = (acknowledged_at IS NULL)),
    ADD CONSTRAINT incident_close_pair CHECK ((closed_by IS NULL) = (close_reason IS NULL));

-- +goose Down
ALTER TABLE incidents DROP CONSTRAINT incident_close_pair, DROP CONSTRAINT incident_acceptance_pair,
    DROP COLUMN close_reason, DROP COLUMN closed_by, DROP COLUMN acknowledged_at, DROP COLUMN acknowledged_by;
