package postgres

import (
	"context"
	"errors"
	"fmt"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// Chaves das travas de transação (pg_advisory_xact_lock). A primeira
// metade separa as travas por destino das travas por IP.
const (
	lockDestination = 1
	lockIP          = 2
)

// Verifications guarda as verificações por código na tabela verifications.
// Cumpre verification.Repository.
type Verifications struct {
	pool *pgxpool.Pool
}

// NewVerifications cria o repositório.
func NewVerifications(pool *pgxpool.Pool) *Verifications {
	return &Verifications{pool: pool}
}

// Create implementa verification.Repository.
func (r *Verifications) Create(
	ctx context.Context,
	v verification.Verification,
	validity time.Duration,
	check func(verification.History) error,
) (verification.Verification, error) {
	// Os limites contam pela chave do destino (e-mail sem o +sufixo).
	limitKey := verification.LimitKey(v.Channel, v.Destination)
	err := pgx.BeginFunc(ctx, r.pool, func(tx pgx.Tx) error {
		// Trava por destino e por IP até o fim da transação. Sempre nesta
		// ordem, para duas transações não esperarem uma pela outra.
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock($1, hashtext($2))`, lockDestination, limitKey); err != nil {
			return fmt.Errorf("trava do destino: %w", err)
		}
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock($1, hashtext($2))`, lockIP, v.IP.String()); err != nil {
			return fmt.Errorf("trava do IP: %w", err)
		}

		history, err := loadHistory(ctx, tx, limitKey, v.IP.String())
		if err != nil {
			return err
		}
		if v.Channel == verification.ChannelSMS {
			if err := loadSMSUsage(ctx, tx, &history); err != nil {
				return err
			}
		}
		if err := check(history); err != nil {
			return err
		}

		// created_at é o mesmo relógio que o histórico usou, lido depois
		// das travas.
		return tx.QueryRow(ctx, `
			INSERT INTO verifications (id, channel, destination, limit_key, purpose, code_hash, status, ip, created_at, expires_at)
			VALUES ($1::uuid, $2, $3, $4, $5, $6, $7, $8::inet, $9::timestamptz, $9::timestamptz + make_interval(secs => $10))
			RETURNING created_at, expires_at`,
			v.ID.String(), v.Channel, v.Destination, limitKey, v.Purpose, v.CodeHash,
			verification.StatusSending, v.IP.String(), history.Now, validity.Seconds(),
		).Scan(&v.CreatedAt, &v.ExpiresAt)
	})
	if err != nil {
		var tooMany *verification.TooManyCodesError
		var tooSoon *verification.ResendTooSoonError
		if errors.As(err, &tooMany) || errors.As(err, &tooSoon) || errors.Is(err, verification.ErrSMSBudgetExhausted) {
			return verification.Verification{}, err
		}
		return verification.Verification{}, fmt.Errorf("postgres: gravar verificação: %w", err)
	}
	v.Status = verification.StatusSending
	return v, nil
}

// loadHistory lê os pedidos recentes do destino (pela chave dos limites) e
// do IP, com o relógio do
// banco. Usa clock_timestamp() e não now(): now() é a hora em que a
// transação começou, antes de esperar pelas travas, e ficaria mais velho que
// um pedido gravado por quem segurava a trava.
func loadHistory(ctx context.Context, tx pgx.Tx, limitKey, ip string) (verification.History, error) {
	h := verification.History{}
	if err := tx.QueryRow(ctx, `SELECT clock_timestamp()`).Scan(&h.Now); err != nil {
		return h, fmt.Errorf("relógio do banco: %w", err)
	}

	rows, err := tx.Query(ctx, `
		SELECT created_at, status FROM verifications
		WHERE limit_key = $1 AND created_at > $2::timestamptz - make_interval(secs => $3)
		ORDER BY created_at DESC`,
		limitKey, h.Now, verification.Retention.Seconds())
	if err != nil {
		return h, fmt.Errorf("histórico do destino: %w", err)
	}
	for rows.Next() {
		var createdAt time.Time
		var status verification.Status
		if err := rows.Scan(&createdAt, &status); err != nil {
			rows.Close()
			return h, fmt.Errorf("histórico do destino: %w", err)
		}
		h.DestinationRequests = append(h.DestinationRequests, createdAt)
		if h.LastSentAt.IsZero() && status != verification.StatusFailed {
			h.LastSentAt = createdAt
		}
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		return h, fmt.Errorf("histórico do destino: %w", err)
	}

	rows, err = tx.Query(ctx, `
		SELECT created_at FROM verifications
		WHERE ip = $1::inet AND created_at > $2::timestamptz - interval '1 hour'
		ORDER BY created_at DESC`,
		ip, h.Now)
	if err != nil {
		return h, fmt.Errorf("histórico do IP: %w", err)
	}
	h.IPRequests, err = pgx.CollectRows(rows, pgx.RowTo[time.Time])
	if err != nil {
		return h, fmt.Errorf("histórico do IP: %w", err)
	}
	return h, nil
}

// loadSMSUsage conta os SMS da API inteira na última hora e nas últimas 24
// horas, para o orçamento (decisão 0022). Sem trava global: pedidos
// simultâneos de destinos e IPs diferentes podem passar juntos do último
// lugar, o que a decisão aceita.
func loadSMSUsage(ctx context.Context, tx pgx.Tx, h *verification.History) error {
	err := tx.QueryRow(ctx, `
		SELECT count(*) FILTER (WHERE created_at > $2::timestamptz - interval '1 hour'), count(*)
		FROM verifications
		WHERE channel = $1 AND created_at > $2::timestamptz - make_interval(secs => $3)`,
		verification.ChannelSMS, h.Now, verification.Retention.Seconds(),
	).Scan(&h.SMSLastHour, &h.SMSLastDay)
	if err != nil {
		return fmt.Errorf("uso do orçamento de SMS: %w", err)
	}
	return nil
}

// SMSConversion conta os celulares que receberam SMS entre 70 e 10 minutos
// atrás e quantos deles confirmaram um código (seção 3.8). Os 10 minutos
// finais ficam de fora porque o código ainda vale. SMS que o provedor
// recusou não contam: o provedor fora do ar não é SMS pumping.
func (r *Verifications) SMSConversion(ctx context.Context) (verification.Conversion, error) {
	var c verification.Conversion
	err := r.pool.QueryRow(ctx, `
		SELECT count(DISTINCT destination), count(DISTINCT destination) FILTER (WHERE status = $2)
		FROM verifications
		WHERE channel = $1 AND status NOT IN ($3, $4)
			AND created_at > now() - interval '70 minutes'
			AND created_at <= now() - interval '10 minutes'`,
		verification.ChannelSMS, verification.StatusConfirmed, verification.StatusFailed, verification.StatusSending,
	).Scan(&c.Destinations, &c.Confirmed)
	if err != nil {
		return c, fmt.Errorf("postgres: conversão dos SMS: %w", err)
	}
	return c, nil
}

// MarkSent implementa verification.Repository.
func (r *Verifications) MarkSent(ctx context.Context, v verification.Verification) error {
	return pgx.BeginFunc(ctx, r.pool, func(tx pgx.Tx) error {
		// Primeiro anula a anterior: o índice único só deixa uma "sent" por
		// destino e finalidade.
		if _, err := tx.Exec(ctx, `
			UPDATE verifications SET status = $1
			WHERE destination = $2 AND purpose = $3 AND status = $4`,
			verification.StatusReplaced, v.Destination, v.Purpose, verification.StatusSent); err != nil {
			return fmt.Errorf("postgres: substituir verificação anterior: %w", err)
		}
		return setStatus(ctx, tx, v.ID, verification.StatusSent)
	})
}

// MarkFailed implementa verification.Repository.
func (r *Verifications) MarkFailed(ctx context.Context, id uuid.UUID) error {
	return setStatus(ctx, r.pool, id, verification.StatusFailed)
}

// execer é o que pgx.Tx e pgxpool.Pool têm em comum para o Exec.
type execer interface {
	Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error)
}

// setStatus tira a verificação de "sending". Falha se ela não estava nesse
// estado.
func setStatus(ctx context.Context, db execer, id uuid.UUID, status verification.Status) error {
	tag, err := db.Exec(ctx, `
		UPDATE verifications SET status = $1
		WHERE id = $2::uuid AND status = $3`,
		status, id.String(), verification.StatusSending)
	if err != nil {
		return fmt.Errorf("postgres: marcar verificação como %s: %w", status, err)
	}
	if tag.RowsAffected() != 1 {
		return fmt.Errorf("postgres: verificação %s não estava em %s", id, verification.StatusSending)
	}
	return nil
}

// DeleteOld apaga as verificações mais velhas que verification.Retention
// (LGPD, seção 3.7) e devolve quantas apagou.
func (r *Verifications) DeleteOld(ctx context.Context) (int64, error) {
	tag, err := r.pool.Exec(ctx, `
		DELETE FROM verifications WHERE created_at < now() - make_interval(secs => $1)`,
		verification.Retention.Seconds())
	if err != nil {
		return 0, fmt.Errorf("postgres: limpar verificações: %w", err)
	}
	return tag.RowsAffected(), nil
}
