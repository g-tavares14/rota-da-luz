package postgres

import (
	"context"
	"errors"
	"fmt"
	"net/netip"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// lockDestination é a primeira metade da chave da trava por destino
// (pg_advisory_xact_lock), para não cruzar com outras travas.
const lockDestination = 1

// ipv6NetworkBits é o tamanho da rede IPv6 do limite mais largo por IP
// (decisão 0023).
const ipv6NetworkBits = 48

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
		now, err := lockDestinationAndClock(ctx, tx, limitKey)
		if err != nil {
			return err
		}

		history, err := loadHistory(ctx, tx, limitKey, v.Purpose, v.Channel, v.IP, now)
		if err != nil {
			return err
		}
		if err := check(history); err != nil {
			return err
		}

		// created_at é o mesmo relógio que o histórico usou, lido depois
		// da trava.
		return tx.QueryRow(ctx, `
			INSERT INTO verifications (id, channel, destination, limit_key, purpose, code_hash, status, ip, created_at, expires_at,panel_user_id)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8::inet, $9::timestamptz, $9::timestamptz + make_interval(secs => $10),$11)
			RETURNING created_at, expires_at`,
			v.ID, v.Channel, v.Destination, limitKey, v.Purpose, v.CodeHash,
			verification.StatusSending, v.IP.String(), history.Now, validity.Seconds(), v.PanelUserID,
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

// lockDestinationAndClock trava só o destino até o fim da transação e lê
// clock_timestamp() logo após adquirir a trava, num único lote de protocolo.
// Sem trava por IP, pedidos de quem divide CGNAT não esperam em fila
// (decisão 0023).
func lockDestinationAndClock(ctx context.Context, tx pgx.Tx, limitKey string) (time.Time, error) {
	var batch pgx.Batch
	batch.Queue(`SELECT pg_advisory_xact_lock($1, hashtext($2))`, lockDestination, limitKey)
	batch.Queue(`SELECT clock_timestamp()`)

	br := tx.SendBatch(ctx, &batch)
	if _, err := br.Exec(); err != nil {
		_ = br.Close()
		return time.Time{}, fmt.Errorf("trava do destino: %w", err)
	}
	var now time.Time
	if err := br.QueryRow().Scan(&now); err != nil {
		_ = br.Close()
		return time.Time{}, fmt.Errorf("relógio do banco: %w", err)
	}
	if err := br.Close(); err != nil {
		return time.Time{}, fmt.Errorf("fechar lote da trava: %w", err)
	}
	return now, nil
}

// loadHistory lê, numa única ida ao banco (pgx.Batch), o histórico recente
// do destino, do IP, da rede IPv6 /48 (quando IPv6) e do orçamento de SMS
// (quando SMS), usando o relógio now já lido depois da trava.
func loadHistory(
	ctx context.Context,
	tx pgx.Tx,
	limitKey string,
	purpose verification.Purpose,
	channel verification.Channel,
	ip netip.Addr,
	now time.Time,
) (verification.History, error) {
	h := verification.History{Now: now, IP: ip}

	var batch pgx.Batch
	batch.Queue(`
		SELECT created_at, status, attempts FROM verifications
		WHERE limit_key = $1 AND purpose = $4 AND created_at > $2::timestamptz - make_interval(secs => $3)
		ORDER BY created_at DESC`,
		limitKey, now, verification.Retention.Seconds(), purpose)
	batch.Queue(`
		SELECT created_at FROM verifications
		WHERE ip = $1::inet AND created_at > $2::timestamptz - interval '1 hour'
		ORDER BY created_at DESC`,
		ip.String(), now)

	hasIPv6Network := ip.Is6()
	if hasIPv6Network {
		network, err := ip.Prefix(ipv6NetworkBits)
		if err != nil {
			return h, fmt.Errorf("rede do IP: %w", err)
		}
		batch.Queue(`
			SELECT created_at FROM verifications
			WHERE ip <<= $1::cidr AND created_at > $2::timestamptz - interval '1 hour'
			ORDER BY created_at DESC`,
			network.String(), now)
	}

	checkSMS := channel == verification.ChannelSMS
	if checkSMS {
		// Sem trava global: pedidos simultâneos de destinos e IPs diferentes
		// podem passar juntos do último lugar, o que a decisão 0022 aceita.
		batch.Queue(`
			SELECT count(*) FILTER (WHERE created_at > $2::timestamptz - interval '1 hour'), count(*)
			FROM verifications
			WHERE channel = $1 AND created_at > $2::timestamptz - make_interval(secs => $3)`,
			verification.ChannelSMS, now, verification.Retention.Seconds())
	}

	br := tx.SendBatch(ctx, &batch)
	defer func() { _ = br.Close() }()

	if err := readDestinationHistory(br, &h); err != nil {
		return h, err
	}
	rows, err := br.Query()
	if err != nil {
		return h, fmt.Errorf("histórico do IP: %w", err)
	}
	h.IPRequests, err = pgx.CollectRows(rows, pgx.RowTo[time.Time])
	if err != nil {
		return h, fmt.Errorf("histórico do IP: %w", err)
	}
	if hasIPv6Network {
		rows, err := br.Query()
		if err != nil {
			return h, fmt.Errorf("histórico da rede do IP: %w", err)
		}
		h.NetworkRequests, err = pgx.CollectRows(rows, pgx.RowTo[time.Time])
		if err != nil {
			return h, fmt.Errorf("histórico da rede do IP: %w", err)
		}
	}
	if checkSMS {
		if err := br.QueryRow().Scan(&h.SMSLastHour, &h.SMSLastDay); err != nil {
			return h, fmt.Errorf("uso do orçamento de SMS: %w", err)
		}
	}
	if err := br.Close(); err != nil {
		return h, fmt.Errorf("fechar lote do histórico: %w", err)
	}
	return h, nil
}

func readDestinationHistory(br pgx.BatchResults, h *verification.History) error {
	rows, err := br.Query()
	if err != nil {
		return fmt.Errorf("histórico do destino: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var createdAt time.Time
		var status verification.Status
		var attempts int
		if err := rows.Scan(&createdAt, &status, &attempts); err != nil {
			return fmt.Errorf("histórico do destino: %w", err)
		}
		h.DestinationRequests = append(h.DestinationRequests, createdAt)
		// A tentativa certa também conta em attempts.
		wrong := attempts
		if status == verification.StatusConfirmed {
			wrong--
		}
		if wrong > 0 {
			h.WrongCodes = append(h.WrongCodes, verification.WrongCodes{RequestedAt: createdAt, Count: wrong})
		}
		if h.LastSentAt.IsZero() && status != verification.StatusFailed {
			h.LastSentAt = createdAt
		}
	}
	if err := rows.Err(); err != nil {
		return fmt.Errorf("histórico do destino: %w", err)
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
		WHERE id = $2 AND status = $3`,
		status, id, verification.StatusSending)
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
	deleted, err := deleteInBatches(ctx, r.pool, deleteBatchSize, `
		DELETE FROM verifications
		WHERE ctid IN (
			SELECT ctid FROM verifications
			WHERE created_at < now() - make_interval(secs => $1)
			LIMIT $2
		)
		AND created_at < now() - make_interval(secs => $1)`,
		verification.Retention.Seconds())
	if err != nil {
		return deleted, fmt.Errorf("postgres: limpar verificações: %w", err)
	}
	return deleted, nil
}
