-- Perfil do peregrino, preenchido no cadastro.
-- Especificação: docs/cadastro/README.md (seções 1, 2.2 e 6)

-- +goose Up
CREATE TABLE profiles (
    -- Um perfil por conta. Apagar a conta apaga o perfil (LGPD).
    account_id      uuid        PRIMARY KEY REFERENCES accounts (id) ON DELETE CASCADE,
    -- Sai igual no certificado.
    full_name       text        NOT NULL CHECK (char_length(full_name) BETWEEN 3 AND 100),
    -- AES-256-GCM: versão da chave (1 byte), nonce (12), CPF cifrado (11) e
    -- autenticação (16). O CPF em texto nunca é guardado.
    cpf_encrypted   bytea       NOT NULL CHECK (length(cpf_encrypted) = 40),
    -- O que o painel vê.
    cpf_masked      text        NOT NULL CHECK (cpf_masked ~ '^•••\.[0-9]{3}\.[0-9]{3}-••$'),
    emergency_name  text        NOT NULL CHECK (char_length(emergency_name) BETWEEN 2 AND 60),
    -- Celular em E.164 (+5512998765432).
    emergency_phone text        NOT NULL CHECK (emergency_phone ~ '^\+[1-9][0-9]{1,14}$'),
    travel_mode     text        NOT NULL CHECK (travel_mode IN ('walk', 'bike')),
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now()
);

-- +goose Down
DROP TABLE profiles;
