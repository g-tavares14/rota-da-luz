-- Contas do app e sessões.
-- Especificação: docs/sessao/README.md (seções 2, 3 e 6)

-- +goose Up
CREATE TABLE accounts (
    id               uuid        PRIMARY KEY,
    -- Celular em E.164 (+5512991234567) ou e-mail em minúsculas, o destino
    -- do código que criou a conta.
    phone            text        UNIQUE,
    email            text        UNIQUE,
    -- Quem liga é o cadastro (nome, documento, contato de emergência).
    profile_complete boolean     NOT NULL DEFAULT false,
    created_at       timestamptz NOT NULL DEFAULT now(),
    CHECK (phone IS NOT NULL OR email IS NOT NULL)
);

-- Uma linha por aparelho conectado. O painel entra aqui também, com
-- panel_user_id, quando o login do painel for implementado.
CREATE TABLE sessions (
    id                    uuid        PRIMARY KEY,
    audience              text        NOT NULL CHECK (audience IN ('app', 'panel')),
    account_id            uuid        REFERENCES accounts (id) ON DELETE CASCADE,
    -- SHA-256 dos tokens. Os tokens em texto nunca são guardados.
    token_hash            bytea       NOT NULL UNIQUE CHECK (length(token_hash) = 32),
    token_expires_at      timestamptz NOT NULL,
    refresh_hash          bytea       UNIQUE CHECK (length(refresh_hash) = 32),
    refresh_expires_at    timestamptz,
    -- O token de renovação anterior, aceito por 2 minutos depois da troca.
    previous_refresh_hash bytea       CHECK (length(previous_refresh_hash) = 32),
    rotated_at            timestamptz,
    -- Prazo máximo: depois dele a sessão termina mesmo sendo usada.
    expires_at            timestamptz NOT NULL,
    last_used_at          timestamptz NOT NULL DEFAULT now(),
    created_at            timestamptz NOT NULL DEFAULT now(),
    ip                    inet        NOT NULL,
    user_agent            text        NOT NULL DEFAULT '',
    revoked_at            timestamptz,
    revoked_reason        text        CHECK (revoked_reason IN
                              ('logout', 'refresh_reuse', 'too_many_sessions', 'user_disabled', 'account_deleted')),
    CHECK ((audience = 'app') = (account_id IS NOT NULL)),
    CHECK ((audience = 'app') = (refresh_hash IS NOT NULL)),
    CHECK ((revoked_at IS NULL) = (revoked_reason IS NULL))
);

-- Renovação pelo token anterior.
CREATE UNIQUE INDEX sessions_previous_refresh_hash_idx ON sessions (previous_refresh_hash)
    WHERE previous_refresh_hash IS NOT NULL;

-- Sessões ativas de uma conta (limite de 5 por conta).
CREATE INDEX sessions_account_id_active_idx ON sessions (account_id, last_used_at DESC)
    WHERE revoked_at IS NULL;

-- Limpeza: vencidas ou revogadas há mais de 30 dias.
CREATE INDEX sessions_expires_at_idx ON sessions (expires_at);

-- +goose Down
DROP TABLE sessions;
DROP TABLE accounts;
