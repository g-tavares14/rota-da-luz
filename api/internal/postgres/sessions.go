package postgres

import (
	"context"
	"errors"
	"fmt"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// Sessions cuida da tabela sessions fora da confirmação do código.
type Sessions struct {
	pool *pgxpool.Pool
}

// NewSessions cria o repositório.
func NewSessions(pool *pgxpool.Pool) *Sessions {
	return &Sessions{pool: pool}
}

// AppSessionByAccessHash acha a sessão do app pelo SHA-256 do token de
// acesso, com a conta dona. Token vencido, sessão revogada ou passada do
// prazo máximo e hash desconhecido dão session.ErrNotFound.
//
// Só lê: o last_used_at do app muda na confirmação e na renovação, que o
// app faz a cada hora enquanto está em uso.
func (r *Sessions) AppSessionByAccessHash(ctx context.Context, accessHash []byte) (session.Current, error) {
	var current session.Current
	var sessionID, accountID string
	var phone, email *string
	err := r.pool.QueryRow(ctx, `
		SELECT s.id::text, a.id::text, a.phone, a.email, a.profile_complete
		FROM sessions s
		JOIN accounts a ON a.id = s.account_id
		WHERE s.token_hash = $1 AND s.audience = 'app' AND s.revoked_at IS NULL
		  AND s.token_expires_at > now() AND s.expires_at > now()`,
		accessHash,
	).Scan(&sessionID, &accountID, &phone, &email, &current.Account.ProfileComplete)
	if errors.Is(err, pgx.ErrNoRows) {
		return session.Current{}, session.ErrNotFound
	}
	if err != nil {
		return session.Current{}, fmt.Errorf("postgres: ler sessão: %w", err)
	}

	if current.ID, err = uuid.Parse(sessionID); err != nil {
		return session.Current{}, fmt.Errorf("postgres: id da sessão: %w", err)
	}
	if current.Account.ID, err = uuid.Parse(accountID); err != nil {
		return session.Current{}, fmt.Errorf("postgres: id da conta: %w", err)
	}
	if phone != nil {
		current.Account.Phone = *phone
	}
	if email != nil {
		current.Account.Email = *email
	}
	return current, nil
}

// DeleteOld apaga as sessões vencidas ou revogadas há mais de
// session.Retention (LGPD) e devolve quantas apagou. Uma sessão do app vence
// no prazo máximo ou quando o token de renovação vence sem uso.
func (r *Sessions) DeleteOld(ctx context.Context) (int64, error) {
	tag, err := r.pool.Exec(ctx, `
		DELETE FROM sessions
		WHERE revoked_at < now() - make_interval(secs => $1)
		   OR expires_at < now() - make_interval(secs => $1)
		   OR refresh_expires_at < now() - make_interval(secs => $1)`,
		session.Retention.Seconds())
	if err != nil {
		return 0, fmt.Errorf("postgres: limpar sessões: %w", err)
	}
	return tag.RowsAffected(), nil
}
