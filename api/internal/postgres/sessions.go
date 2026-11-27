package postgres

import (
	"context"
	"fmt"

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
