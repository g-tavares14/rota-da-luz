package postgres

import (
	"context"
	"errors"
	"fmt"
	"time"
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
// O last_used_at do app muda na confirmação e na renovação, que o app faz a
// cada hora enquanto está em uso. Só o primeiro uso de cada token de acesso
// grava: marca access_used_at, a prova de que o app recebeu o par da última
// troca (seção 3.2 da especificação da sessão). Os outros pedidos só leem.
func (r *Sessions) AppSessionByAccessHash(ctx context.Context, accessHash []byte) (session.Current, error) {
	var current session.Current
	var sessionID, accountID string
	var phone, email *string
	// O UPDATE repete o token_hash: se uma renovação trocar o par enquanto
	// ele espera a trava da linha, a releitura do PostgreSQL não marca o par
	// novo como usado.
	err := r.pool.QueryRow(ctx, `
		WITH found AS (
			SELECT s.id, s.access_used_at IS NULL AS first_use, a.id AS account_id,
			       a.phone, a.email, a.profile_complete
			FROM sessions s
			JOIN accounts a ON a.id = s.account_id
			WHERE s.token_hash = $1 AND s.audience = 'app' AND s.revoked_at IS NULL
			  AND s.token_expires_at > now() AND s.expires_at > now()
		), marked AS (
			UPDATE sessions SET access_used_at = now()
			FROM found
			WHERE found.first_use AND sessions.id = found.id
			  AND sessions.token_hash = $1 AND sessions.access_used_at IS NULL
		)
		SELECT id::text, account_id::text, phone, email, profile_complete
		FROM found`,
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

// RefreshApp implementa session.Repository: numa transação só, trava a
// sessão do app pelo hash do token de renovação atual ou anterior, chama
// decide e grava a troca ou a revogação (seção 3.2 da especificação da
// sessão).
//
// O FOR UPDATE faz duas renovações ao mesmo tempo esperarem uma pela outra.
// A segunda relê a linha já trocada: o token dela virou o anterior e o par
// novo ainda não foi usado, então decide repete a troca e só um par fica
// valendo.
func (r *Sessions) RefreshApp(
	ctx context.Context,
	refreshHash []byte,
	decide func(s session.Stored, now time.Time) (session.RefreshAction, error),
	next session.Rotation,
) (session.Account, session.Expiry, error) {
	var account session.Account
	var expiry session.Expiry
	var outcome error

	err := pgx.BeginFunc(ctx, r.pool, func(tx pgx.Tx) error {
		stored, acc, err := lockAppSessionByRefresh(ctx, tx, refreshHash)
		if errors.Is(err, pgx.ErrNoRows) {
			outcome = session.ErrInvalidRefreshToken
			return nil
		}
		if err != nil {
			return err
		}
		// O relógio é lido depois da trava, como na confirmação do código.
		var now time.Time
		if err := tx.QueryRow(ctx, `SELECT clock_timestamp()`).Scan(&now); err != nil {
			return fmt.Errorf("relógio do banco: %w", err)
		}

		action, decideErr := decide(stored, now)
		switch action {
		case session.RefreshRotate, session.RefreshRetry:
			expiry, err = rotateAppSession(ctx, tx, stored.ID, next, action == session.RefreshRotate, now)
			if err != nil {
				return err
			}
			if err := markAccountSeen(ctx, tx, acc.ID, now); err != nil {
				return err
			}
			account = acc
		case session.RefreshRevoke:
			if err := revokeSession(ctx, tx, stored.ID, session.RevokedRefreshReuse, now); err != nil {
				return err
			}
		}
		outcome = decideErr
		return nil
	})
	if err != nil {
		return session.Account{}, session.Expiry{}, fmt.Errorf("postgres: renovar sessão: %w", err)
	}
	if outcome != nil {
		return session.Account{}, session.Expiry{}, outcome
	}
	return account, expiry, nil
}

// lockAppSessionByRefresh lê com FOR UPDATE a sessão do app que tem o hash
// como token de renovação atual, anterior ou tirado do lugar (decisão 0020),
// com a conta dona. Os três são únicos no banco (migrações 00002 e 00007).
func lockAppSessionByRefresh(ctx context.Context, tx pgx.Tx, refreshHash []byte) (session.Stored, session.Account, error) {
	var stored session.Stored
	var account session.Account
	var sessionID, accountID string
	var rotatedAt *time.Time
	err := tx.QueryRow(ctx, `
		SELECT s.id::text, s.revoked_at IS NOT NULL, s.expires_at, s.refresh_expires_at,
		       s.rotated_at, s.refresh_hash <> $1, s.access_used_at IS NOT NULL,
		       s.orphaned_refresh_hash IS NOT DISTINCT FROM $1,
		       a.id::text, a.profile_complete
		FROM sessions s
		JOIN accounts a ON a.id = s.account_id
		WHERE s.audience = 'app'
		  AND (s.refresh_hash = $1 OR s.previous_refresh_hash = $1 OR s.orphaned_refresh_hash = $1)
		FOR UPDATE OF s`,
		refreshHash,
	).Scan(&sessionID, &stored.Revoked, &stored.ExpiresAt, &stored.RefreshExpiresAt,
		&rotatedAt, &stored.Previous, &stored.AccessUsed, &stored.Orphaned, &accountID, &account.ProfileComplete)
	if errors.Is(err, pgx.ErrNoRows) {
		return stored, account, err
	}
	if err != nil {
		return stored, account, fmt.Errorf("ler sessão: %w", err)
	}

	if stored.ID, err = uuid.Parse(sessionID); err != nil {
		return stored, account, fmt.Errorf("id da sessão: %w", err)
	}
	if account.ID, err = uuid.Parse(accountID); err != nil {
		return stored, account, fmt.Errorf("id da conta: %w", err)
	}
	if rotatedAt != nil {
		stored.RotatedAt = *rotatedAt
	}
	return stored, account, nil
}

// rotateAppSession grava o par novo. Na troca normal (rotate), o token de
// renovação atual vira o anterior e rotated_at marca a hora; no pedido
// repetido com o anterior, o anterior e rotated_at ficam como estão, e o
// token de renovação atual vira o tirado do lugar (decisão 0020). O par
// novo ainda não foi usado (access_used_at nulo). O token de renovação
// ganha mais 90 dias sem uso, sem passar do prazo máximo da sessão.
func rotateAppSession(ctx context.Context, tx pgx.Tx, id uuid.UUID, next session.Rotation, rotate bool, now time.Time) (session.Expiry, error) {
	var expiry session.Expiry
	err := tx.QueryRow(ctx, `
		UPDATE sessions SET
			previous_refresh_hash = CASE WHEN $4 THEN refresh_hash ELSE previous_refresh_hash END,
			orphaned_refresh_hash = CASE WHEN $4 THEN orphaned_refresh_hash ELSE refresh_hash END,
			rotated_at = CASE WHEN $4 THEN $5::timestamptz ELSE rotated_at END,
			token_hash = $2,
			access_used_at = NULL,
			token_expires_at = LEAST($5::timestamptz + make_interval(secs => $6), expires_at),
			refresh_hash = $3,
			refresh_expires_at = LEAST($5::timestamptz + make_interval(secs => $7), expires_at),
			last_used_at = $5
		WHERE id = $1::uuid
		RETURNING token_expires_at, refresh_expires_at`,
		id.String(), next.AccessHash, next.RefreshHash, rotate, now,
		next.Policy.AccessTTL.Seconds(), next.Policy.RefreshIdle.Seconds(),
	).Scan(&expiry.AccessExpiresAt, &expiry.RefreshExpiresAt)
	if err != nil {
		return expiry, fmt.Errorf("trocar tokens: %w", err)
	}
	return expiry, nil
}

// markAccountSeen grava o uso da conta, para a limpeza das contas paradas.
//
// Se a conta estiver travada, segue sem gravar. A confirmação do código
// trava a conta e depois as sessões dela; a renovação já travou a sessão, e
// esperar pela conta daria um deadlock entre as duas. Quem costuma travar a
// conta é a própria confirmação, que também grava o uso, e perder uma
// renovação não faz diferença num prazo de 2 anos.
func markAccountSeen(ctx context.Context, tx pgx.Tx, id uuid.UUID, now time.Time) error {
	_, err := tx.Exec(ctx, `
		UPDATE accounts SET last_seen_at = $2
		WHERE id = (SELECT id FROM accounts WHERE id = $1::uuid FOR NO KEY UPDATE SKIP LOCKED)`,
		id.String(), now)
	if err != nil {
		return fmt.Errorf("gravar uso da conta: %w", err)
	}
	return nil
}

// revokeSession derruba a sessão com o motivo.
func revokeSession(ctx context.Context, tx pgx.Tx, id uuid.UUID, reason session.RevokedReason, now time.Time) error {
	_, err := tx.Exec(ctx, `
		UPDATE sessions SET revoked_at = $2, revoked_reason = $3
		WHERE id = $1::uuid AND revoked_at IS NULL`,
		id.String(), now, reason)
	if err != nil {
		return fmt.Errorf("revogar sessão: %w", err)
	}
	return nil
}

// RevokeApp implementa session.Repository: derruba a sessão do app com o
// motivo, pelo relógio do banco. Uma sessão já derrubada fica com o motivo
// e a hora dela: sair de uma sessão que o reuso do token já derrubou não
// apaga o rastro do reuso.
func (r *Sessions) RevokeApp(ctx context.Context, id uuid.UUID, reason session.RevokedReason) error {
	_, err := r.pool.Exec(ctx, `
		UPDATE sessions SET revoked_at = now(), revoked_reason = $2
		WHERE id = $1::uuid AND audience = 'app' AND revoked_at IS NULL`,
		id.String(), reason)
	if err != nil {
		return fmt.Errorf("postgres: revogar sessão: %w", err)
	}
	return nil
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
