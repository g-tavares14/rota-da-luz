-- Índices para escala: orçamento e conversão de SMS (sem Seq Scan) e limpeza
-- de sessões antigas por revogação ou vencimento do token de renovação.

-- +goose Up
-- Orçamento global de SMS e alerta de conversão (decisão 0022): lê só os
-- pedidos por SMS na janela, sem varrer os pedidos de e-mail.
CREATE INDEX verifications_sms_created_at_idx ON verifications (created_at)
    WHERE channel = 'sms';

-- Limpeza de sessões (LGPD): evita Seq Scan na tabela inteira ao apagar
-- sessões revogadas ou com o token de renovação vencido há mais de 30 dias.
CREATE INDEX sessions_revoked_at_idx ON sessions (revoked_at)
    WHERE revoked_at IS NOT NULL;

CREATE INDEX sessions_refresh_expires_at_idx ON sessions (refresh_expires_at)
    WHERE refresh_expires_at IS NOT NULL;

-- +goose Down
DROP INDEX sessions_refresh_expires_at_idx;
DROP INDEX sessions_revoked_at_idx;
DROP INDEX verifications_sms_created_at_idx;
