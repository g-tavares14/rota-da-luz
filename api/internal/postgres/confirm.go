package postgres

import (
	"context"
	"errors"
	"fmt"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// ConfirmAppLogin implementa verification.Repository: numa transação só,
// trava a verificação, aplica a tentativa com decide e, se o código estiver
// certo, encontra ou cria a conta do destino e grava a sessão nova.
//
// O erro de decide (código errado, vencido...) volta como está, depois do
// COMMIT: a tentativa errada fica gravada.
func (r *Verifications) ConfirmAppLogin(
	ctx context.Context,
	id uuid.UUID,
	decide func(v verification.Verification, now time.Time) (verification.Verification, error),
	newSession session.NewApp,
) (session.Account, session.Expiry, error) {
	var account session.Account
	var expiry session.Expiry
	var outcome error

	err := pgx.BeginFunc(ctx, r.pool, func(tx pgx.Tx) error {
		v, err := lockVerification(ctx, tx, id)
		if errors.Is(err, pgx.ErrNoRows) {
			outcome = verification.ErrVerificationNotFound
			return nil
		}
		if err != nil {
			return err
		}
		// O relógio é lido depois da trava: quem esperou a confirmação de
		// outro não pode usar a hora de antes da espera.
		var now time.Time
		if err := tx.QueryRow(ctx, `SELECT clock_timestamp()`).Scan(&now); err != nil {
			return fmt.Errorf("relógio do banco: %w", err)
		}

		decided, decideErr := decide(v, now)
		if decided.Attempts != v.Attempts {
			if err := saveAttempt(ctx, tx, decided, now); err != nil {
				return err
			}
		}
		if decideErr != nil {
			outcome = decideErr
			return nil
		}

		account, err = findOrCreateAccount(ctx, tx, decided.Channel, decided.Destination, now)
		if err != nil {
			return err
		}
		expiry, err = createAppSession(ctx, tx, account.ID, newSession, now)
		return err
	})
	if err != nil {
		return session.Account{}, session.Expiry{}, fmt.Errorf("postgres: confirmar código: %w", err)
	}
	if outcome != nil {
		return session.Account{}, session.Expiry{}, outcome
	}
	return account, expiry, nil
}

// lockVerification lê a verificação com FOR UPDATE: duas confirmações ao
// mesmo tempo esperam uma pela outra (seção 3.6), assim não passam das 5
// tentativas nem usam o mesmo código duas vezes.
func lockVerification(ctx context.Context, tx pgx.Tx, id uuid.UUID) (verification.Verification, error) {
	v := verification.Verification{ID: id}
	err := tx.QueryRow(ctx, `
		SELECT channel, destination, purpose, code_hash, status, attempts, created_at, expires_at
		FROM verifications WHERE id = $1::uuid
		FOR UPDATE`,
		id.String(),
	).Scan(&v.Channel, &v.Destination, &v.Purpose, &v.CodeHash, &v.Status, &v.Attempts, &v.CreatedAt, &v.ExpiresAt)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return v, fmt.Errorf("ler verificação: %w", err)
	}
	return v, err
}

// saveAttempt grava as tentativas e o estado depois de uma tentativa.
func saveAttempt(ctx context.Context, tx pgx.Tx, v verification.Verification, now time.Time) error {
	_, err := tx.Exec(ctx, `
		UPDATE verifications
		SET attempts = $2, status = $3,
		    confirmed_at = CASE WHEN $3 = $4 THEN $5::timestamptz END
		WHERE id = $1::uuid`,
		v.ID.String(), v.Attempts, v.Status, verification.StatusConfirmed, now)
	if err != nil {
		return fmt.Errorf("gravar tentativa: %w", err)
	}
	return nil
}

// Encontrar ou criar a conta pelo celular ou pelo e-mail e marcar o uso
// dela. Uma consulta para cada coluna, sem montar SQL. O UPDATE trava a
// conta: duas confirmações dela criam as sessões uma de cada vez, para o
// limite de sessões por conta valer.
const (
	insertAccountByPhone = `INSERT INTO accounts (id, phone) VALUES ($1::uuid, $2) ON CONFLICT (phone) DO NOTHING`
	touchAccountByPhone  = `UPDATE accounts SET last_seen_at = $2 WHERE phone = $1 RETURNING id::text, profile_complete`
	insertAccountByEmail = `INSERT INTO accounts (id, email) VALUES ($1::uuid, $2) ON CONFLICT (email) DO NOTHING`
	touchAccountByEmail  = `UPDATE accounts SET last_seen_at = $2 WHERE email = $1 RETURNING id::text, profile_complete`
)

func findOrCreateAccount(ctx context.Context, tx pgx.Tx, channel verification.Channel, destination string, now time.Time) (session.Account, error) {
	insert, touch := insertAccountByPhone, touchAccountByPhone
	if channel == verification.ChannelEmail {
		insert, touch = insertAccountByEmail, touchAccountByEmail
	}
	if _, err := tx.Exec(ctx, insert, uuid.NewV4().String(), destination); err != nil {
		return session.Account{}, fmt.Errorf("criar conta: %w", err)
	}

	var account session.Account
	var id string
	if err := tx.QueryRow(ctx, touch, destination, now).Scan(&id, &account.ProfileComplete); err != nil {
		return account, fmt.Errorf("ler conta: %w", err)
	}
	parsed, err := uuid.Parse(id)
	if err != nil {
		return account, fmt.Errorf("id da conta: %w", err)
	}
	account.ID = parsed
	return account, nil
}

// createAppSession grava a sessão nova e revoga as mais velhas além do
// limite por conta (seção 3.5). Os prazos saem do relógio do banco.
func createAppSession(ctx context.Context, tx pgx.Tx, accountID uuid.UUID, s session.NewApp, now time.Time) (session.Expiry, error) {
	var expiry session.Expiry
	err := tx.QueryRow(ctx, `
		INSERT INTO sessions (
			id, audience, account_id, token_hash, token_expires_at,
			refresh_hash, refresh_expires_at, expires_at,
			last_used_at, created_at, ip, user_agent)
		VALUES (
			$1::uuid, 'app', $2::uuid, $3, $5::timestamptz + make_interval(secs => $6),
			$4, LEAST($5::timestamptz + make_interval(secs => $7), $5::timestamptz + make_interval(secs => $8)),
			$5::timestamptz + make_interval(secs => $8),
			$5, $5, $9::inet, $10)
		RETURNING token_expires_at, refresh_expires_at`,
		s.ID.String(), accountID.String(), s.AccessHash, s.RefreshHash, now,
		s.Policy.AccessTTL.Seconds(), s.Policy.RefreshIdle.Seconds(), s.Policy.MaxAge.Seconds(),
		s.IP.String(), s.UserAgent,
	).Scan(&expiry.AccessExpiresAt, &expiry.RefreshExpiresAt)
	if err != nil {
		return expiry, fmt.Errorf("gravar sessão: %w", err)
	}

	// Conta só as ativas: vencidas não ocupam vaga.
	_, err = tx.Exec(ctx, `
		UPDATE sessions SET revoked_at = $2, revoked_reason = $3
		WHERE id IN (
			SELECT id FROM sessions
			WHERE account_id = $1::uuid AND revoked_at IS NULL
			  AND expires_at > $2 AND refresh_expires_at > $2
			ORDER BY last_used_at DESC, created_at DESC
			OFFSET $4)`,
		accountID.String(), now, session.RevokedTooManySessions, s.Policy.MaxPerAccount)
	if err != nil {
		return expiry, fmt.Errorf("revogar sessões além do limite: %w", err)
	}
	return expiry, nil
}
