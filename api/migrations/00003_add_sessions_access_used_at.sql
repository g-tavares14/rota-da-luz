-- Primeiro uso do token de acesso atual do app.
-- Especificação: docs/sessao/README.md (seções 3.2 e 6)

-- +goose Up
-- Prova que o app recebeu o par da última troca. Volta a nulo a cada par
-- novo. Enquanto estiver nulo, o token de renovação anterior ainda renova:
-- a resposta da troca pode ter se perdido com o peregrino sem sinal.
ALTER TABLE sessions ADD COLUMN access_used_at timestamptz;

-- +goose Down
ALTER TABLE sessions DROP COLUMN access_used_at;
