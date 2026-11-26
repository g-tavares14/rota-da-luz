-- Verificações por código (SMS e e-mail).
-- Especificação: docs/verificacao-por-codigo/README.md

-- +goose Up
CREATE TABLE verifications (
    id           uuid        PRIMARY KEY,
    channel      text        NOT NULL CHECK (channel IN ('sms', 'email')),
    -- Celular em E.164 (+5512991234567) ou e-mail em minúsculas.
    destination  text        NOT NULL,
    purpose      text        NOT NULL CHECK (purpose IN ('app_login', 'panel_login')),
    -- HMAC-SHA256(chave, id:código). O código em texto nunca é guardado.
    code_hash    bytea       NOT NULL CHECK (length(code_hash) = 32),
    status       text        NOT NULL DEFAULT 'sending'
                             CHECK (status IN ('sending', 'sent', 'failed', 'confirmed', 'blocked', 'replaced')),
    attempts     smallint    NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 5),
    -- Quem pediu, para o limite por IP.
    ip           inet        NOT NULL,
    -- Datas pelo relógio do PostgreSQL, para várias instâncias da API não
    -- discordarem.
    created_at   timestamptz NOT NULL DEFAULT now(),
    expires_at   timestamptz NOT NULL,
    confirmed_at timestamptz
);

-- Limites por destino e busca do último envio.
CREATE INDEX verifications_destination_created_at_idx ON verifications (destination, created_at DESC);

-- Limite por IP.
CREATE INDEX verifications_ip_created_at_idx ON verifications (ip, created_at DESC);

-- Só um código valendo por destino e finalidade.
CREATE UNIQUE INDEX verifications_one_active_idx ON verifications (destination, purpose)
    WHERE status = 'sent';

-- Limpeza diária (LGPD): apaga o que tem mais de 24 horas.
CREATE INDEX verifications_created_at_idx ON verifications (created_at);

-- +goose Down
DROP TABLE verifications;
