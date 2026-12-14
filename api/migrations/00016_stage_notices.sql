-- +goose Up
-- Avisos temporários da equipe (docs/avisos), fora do pacote offline.
CREATE TABLE stage_notices (
    id            uuid PRIMARY KEY,
    route_id      smallint NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    route_version integer NOT NULL CHECK (route_version > 0),
    kind          text NOT NULL CHECK (kind IN ('weather', 'closure', 'detour', 'general')),
    title         text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 80),
    message       text NOT NULL CHECK (char_length(message) BETWEEN 1 AND 160),
    published_at  timestamptz NOT NULL,
    expires_at    timestamptz NOT NULL,
    closed_at     timestamptz,
    CHECK (expires_at > published_at AND expires_at <= published_at + interval '168 hours')
);

CREATE INDEX stage_notices_active ON stage_notices (route_id, expires_at)
    WHERE closed_at IS NULL;
CREATE INDEX stage_notices_retention ON stage_notices (LEAST(expires_at, closed_at));

-- A identidade da etapa no momento da publicação não pode depender das
-- linhas de stages: o importador as apaga e recria na mesma transação.
CREATE TABLE notice_stages (
    notice_id  uuid NOT NULL REFERENCES stage_notices (id) ON DELETE CASCADE,
    number     smallint NOT NULL CHECK (number > 0),
    start_town text NOT NULL,
    end_town   text NOT NULL,
    PRIMARY KEY (notice_id, number)
);

-- +goose Down
DROP TABLE notice_stages;
DROP TABLE stage_notices;
