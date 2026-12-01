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
	// Repete o filtro fora da subconsulta: se a pessoa entrar enquanto o lote
	// espera a confirmação, o PostgreSQL reavalia last_seen_at e preserva a conta.
	deleted, err := deleteInBatches(ctx, r.pool, deleteBatchSize, `
		DELETE FROM accounts
		WHERE ctid IN (
			SELECT ctid FROM accounts
			WHERE last_seen_at < now() - make_interval(years => $1)
			LIMIT $2
		)
		AND last_seen_at < now() - make_interval(years => $1)`,
		session.AccountRetentionYears)
	if err != nil {
		return deleted, fmt.Errorf("postgres: limpar contas: %w", err)
	}
	return deleted, nil
}
