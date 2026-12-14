package postgres

import (
	"context"
	"errors"
	"net/netip"
	"strings"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// PanelUser é a projeção pública da sessão da equipe.
type PanelUser struct {
	ID   uuid.UUID `json:"id"`
	Name string    `json:"name"`
}

// Challenge só é preenchido depois de validar a senha.
type Challenge struct {
	ID      uuid.UUID
	Phone   string
	RetryAt *time.Time
}

// Password serializa tentativas pelo endereço e e-mail para impedir corridas.
func (p Panel) Password(ctx context.Context, email, password string, ip netip.Addr) (Challenge, error) {
	var c Challenge
	email = strings.ToLower(strings.TrimSpace(email))
	err := pgx.BeginFunc(ctx, p.Pool, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, "SELECT pg_advisory_xact_lock(105, hashtext($1)),pg_advisory_xact_lock(106,hashtext($2))", ip.String(), email); err != nil {
			return err
		}
		err := tx.QueryRow(ctx, `SELECT greatest(
 (SELECT created_at+interval '15 minutes' FROM panel_login_attempts WHERE email=$1 AND NOT success AND created_at>now()-interval '15 minutes' ORDER BY created_at DESC OFFSET 4 LIMIT 1),
 (SELECT created_at+interval '1 hour' FROM panel_login_attempts WHERE ip=$2 AND NOT success AND created_at>now()-interval '1 hour' ORDER BY created_at DESC OFFSET 19 LIMIT 1))`, email, ip.String()).Scan(&c.RetryAt)
		if err != nil || c.RetryAt != nil {
			return err
		}
		var hash string
		var active bool
		var userID *uuid.UUID
		err = tx.QueryRow(ctx, "SELECT id,phone,password_hash,disabled_at IS NULL FROM panel_users WHERE email=$1 FOR SHARE", email).Scan(&userID, &c.Phone, &hash, &active)
		if err != nil && !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		ok := matchesPassword(password, hash) && active
		if ok {
			c.ID = *userID
		} else {
			c.Phone = ""
		}
		_, err = tx.Exec(ctx, "INSERT INTO panel_login_attempts(email,ip,panel_user_id,success) VALUES($1,$2,$3,$4)", email, ip.String(), userID, ok)
		return err
	})
	return c, err
}

// Confirm grava a tentativa e a sessão na mesma transação. Uma senha
// alterada invalida códigos pedidos antes da troca.
func (p Panel) Confirm(ctx context.Context, req verification.ConfirmRequest, hasher verification.Hasher, token string) (PanelUser, error) {
	var user PanelUser
	var outcome error
	err := pgx.BeginFunc(ctx, p.Pool, func(tx pgx.Tx) error {
		v, err := lockVerification(ctx, tx, req.ID)
		if errors.Is(err, pgx.ErrNoRows) {
			return verification.ErrVerificationNotFound
		}
		if err != nil {
			return err
		}
		var now time.Time
		if err = tx.QueryRow(ctx, "SELECT clock_timestamp()").Scan(&now); err != nil {
			return err
		}
		decided, decision := verification.DefaultLimits.Decide(v, verification.PurposePanelLogin, now, func(v verification.Verification) bool { return hasher.Check(v.CodeHash, v.ID, req.Code) })
		if decided.Attempts != v.Attempts {
			if err = saveAttempt(ctx, tx, decided, now); err != nil {
				return err
			}
		}
		if decision != nil {
			outcome = decision
			return nil
		}
		err = tx.QueryRow(ctx, `SELECT u.id,u.name FROM panel_users u JOIN verifications v ON u.id=v.panel_user_id
 WHERE v.id=$1 AND u.disabled_at IS NULL AND u.password_changed_at<=v.created_at FOR SHARE OF u`, req.ID).Scan(&user.ID, &user.Name)
		if errors.Is(err, pgx.ErrNoRows) {
			return verification.ErrVerificationNotFound
		}
		if err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `INSERT INTO sessions(id,audience,panel_user_id,token_hash,token_expires_at,expires_at,ip,user_agent)
 VALUES($1,'panel',$2,$3,now()+interval '12 hours',now()+interval '12 hours',$4,left($5,512))`, uuid.NewV4(), user.ID, session.Hash(token), req.IP.String(), req.UserAgent)
		return err
	})
	if err != nil {
		return PanelUser{}, err
	}
	return user, outcome
}

// Current controla o prazo absoluto e o tempo de inatividade no relógio do banco.
func (p Panel) Current(ctx context.Context, token string) (PanelUser, error) {
	return p.current(ctx, token, true)
}

// Observe verifica a sessão sem renovar a inatividade por consultas automáticas.
func (p Panel) Observe(ctx context.Context, token string) (PanelUser, error) {
	return p.current(ctx, token, false)
}

func (p Panel) current(ctx context.Context, token string, touch bool) (PanelUser, error) {
	var user PanelUser
	err := p.Pool.QueryRow(ctx, `WITH active AS (
 SELECT u.id,u.name,s.id sid,s.last_used_at FROM sessions s JOIN panel_users u ON u.id=s.panel_user_id
 WHERE s.audience='panel' AND s.token_hash=$1 AND s.revoked_at IS NULL AND u.disabled_at IS NULL
 AND s.expires_at>now() AND s.last_used_at>now()-interval '8 hours'
 ), touched AS (UPDATE sessions SET last_used_at=now() FROM active WHERE $2 AND sessions.id=active.sid AND active.last_used_at<now()-interval '1 minute')
 SELECT id,name FROM active`, session.Hash(token), touch).Scan(&user.ID, &user.Name)
	return user, err
}

// Logout encerra apenas a sessão atual do navegador.
func (p Panel) Logout(ctx context.Context, token string) error {
	_, err := p.Pool.Exec(ctx, "UPDATE sessions SET revoked_at=now(),revoked_reason='logout' WHERE audience='panel' AND token_hash=$1 AND revoked_at IS NULL", session.Hash(token))
	return err
}

// DeleteOld aplica a retenção do histórico de entrada.
func (p Panel) DeleteOld(ctx context.Context) (int64, error) {
	return deleteInBatches(ctx, p.Pool, deleteBatchSize, "DELETE FROM panel_login_attempts WHERE id IN (SELECT id FROM panel_login_attempts WHERE created_at<now()-interval '90 days' LIMIT $1)")
}
