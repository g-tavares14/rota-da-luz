-- Ensaio local com dados sintéticos. As rotas permanecem desligadas por
-- padrão. A exclusão da conta leva o pedido, seus eventos e o PDF.
-- +goose Up
ALTER TABLE panel_users ADD COLUMN certificate_reviewer boolean NOT NULL DEFAULT false;

-- Os carimbos ainda não distinguem viagens. Nem trocar a versão do pacote
-- nem repetir o pedido de outro aparelho pode abrir uma nova emissão.
CREATE TABLE certificate_requests (
    id uuid PRIMARY KEY,
    account_id uuid NOT NULL UNIQUE REFERENCES accounts ON DELETE CASCADE,
    route_version integer NOT NULL CHECK (route_version > 0),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    status text NOT NULL DEFAULT 'received'
        CHECK (status IN ('received','in_review','approved','issued','rejected')),
    manual_review boolean NOT NULL DEFAULT false,
    reviewer_id uuid REFERENCES panel_users,
    reason text CHECK (char_length(trim(reason)) BETWEEN 1 AND 500),
    reviewed_at timestamptz,
    code text UNIQUE CHECK (code ~ '^[0-9a-f]{32}$'),
    issuer text,
    issued_at timestamptz,
    pdf bytea,
    CHECK ((reviewer_id IS NULL) = (reason IS NULL)),
    CHECK ((reviewer_id IS NULL) = (reviewed_at IS NULL)),
    CHECK (reviewer_id IS NULL OR status IN ('approved','issued','rejected')),
    CHECK (status <> 'rejected' OR reviewer_id IS NOT NULL),
    CHECK (code IS NULL OR status <> 'received'),
    CHECK ((status = 'issued') = (pdf IS NOT NULL)),
    CHECK ((status = 'issued') = (issued_at IS NOT NULL)),
    CHECK (status <> 'issued' OR (issuer IS NOT NULL AND code IS NOT NULL))
);

CREATE TABLE certificate_events (
    id uuid PRIMARY KEY,
    request_id uuid NOT NULL REFERENCES certificate_requests ON DELETE CASCADE
);
CREATE INDEX certificate_events_request ON certificate_events(request_id);

-- +goose Down
DROP TABLE certificate_events;
DROP TABLE certificate_requests;
ALTER TABLE panel_users DROP COLUMN certificate_reviewer;
