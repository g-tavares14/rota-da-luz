package postgres

import (
	"context"
	"fmt"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// Accounts cuida da tabela accounts fora da confirmação do código.
type Accounts struct {
	pool *pgxpool.Pool
}

// NewAccounts cria o repositório.
func NewAccounts(pool *pgxpool.Pool) *Accounts {
	return &Accounts{pool: pool}
}

// DeleteOld apaga as contas sem uso há session.AccountRetentionYears anos
// (LGPD) e devolve quantas apagou. O perfil e as sessões somem junto, na
// mesma transação (ON DELETE CASCADE).
//
// Se a pessoa entrar enquanto a limpeza roda, o DELETE espera a confirmação
// e confere de novo o último uso: a conta fica.
func (r *Accounts) DeleteOld(ctx context.Context) (int64, error) {
	tag, err := r.pool.Exec(ctx, `
		DELETE FROM accounts
		WHERE last_seen_at < now() - make_interval(years => $1)`,
		session.AccountRetentionYears)
	if err != nil {
		return 0, fmt.Errorf("postgres: limpar contas: %w", err)
	}
	return tag.RowsAffected(), nil
}
