package postgres

import (
	"context"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
)

// Incidents persiste o SOS antes de qualquer tentativa de aviso.
type Incidents struct{ Pool *pgxpool.Pool }

// Open só devolve o destinatário a quem inseriu o alerta. A restrição única
// protege inclusive contra pedidos simultâneos em instâncias diferentes.
func (p Incidents) Open(ctx context.Context, account, id uuid.UUID, at time.Time, r incident.Reading) (incident.State, string, bool, error) {
	var state incident.State
	var phone string
	var created bool
	err := pgx.BeginFunc(ctx, p.Pool, func(tx pgx.Tx) error {
		if err := tx.QueryRow(ctx, `SELECT coalesce((SELECT emergency_phone FROM profiles WHERE account_id=$1),'')`, account).Scan(&phone); err != nil {
			return err
		}
		tag, err := tx.Exec(ctx, `INSERT INTO incidents(id,account_id,recorded_at,battery_pct,position,accuracy_m,position_at,contact_status,walk_id)
 VALUES($1,$2,$3,$4,ST_SetSRID(ST_MakePoint($5::float8,$6::float8),4326)::geography,$7,$8,
 CASE WHEN $9 THEN 'pending' ELSE 'no_contact' END,$10) ON CONFLICT(id) DO NOTHING`, id, account, at, r.Battery, r.Lon, r.Lat, r.Accuracy, r.At, phone != "", r.WalkID)
		if err != nil {
			return err
		}
		created = tag.RowsAffected() == 1
		if !created {
			phone = ""
		}
		state, err = readIncident(ctx, tx, account, id)
		return err
	})
	return state, phone, created, err
}

type incidentReader interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}

func readIncident(ctx context.Context, q incidentReader, account, id uuid.UUID) (incident.State, error) {
	var s incident.State
	err := q.QueryRow(ctx, `SELECT id::text,status,received_at,
 CASE WHEN contact_status='pending' AND received_at<now()-interval '30 seconds'
 THEN 'failed' ELSE contact_status END FROM incidents WHERE id=$1 AND account_id=$2`, id, account).Scan(&s.ID, &s.Status, &s.ReceivedAt, &s.ContactStatus)
	s.ReceivedAt = s.ReceivedAt.UTC()
	return s, err
}

// Get não distingue id desconhecido de alerta de outra conta.
func (p Incidents) Get(ctx context.Context, account, id uuid.UUID) (incident.State, error) {
	return readIncident(ctx, p.Pool, account, id)
}

// Contact registra o resultado do envio sem armazenar o telefone na ocorrência.
func (p Incidents) Contact(ctx context.Context, account, id uuid.UUID, status string) error {
	_, err := p.Pool.Exec(ctx, "UPDATE incidents SET contact_status=$3 WHERE id=$1 AND account_id=$2 AND contact_status='pending'", id, account, status)
	return err
}

// Update serializa a leitura com o encerramento. Uma leitura antiga ou
// repetida não pode substituir nem a posição nem a carga mais recente.
func (p Incidents) Update(ctx context.Context, account, id uuid.UUID, r incident.Reading) error {
	return pgx.BeginFunc(ctx, p.Pool, func(tx pgx.Tx) error {
		var closed bool
		err := tx.QueryRow(ctx, "SELECT closed_at IS NOT NULL FROM incidents WHERE id=$1 AND account_id=$2 FOR UPDATE", id, account).Scan(&closed)
		if err != nil {
			return err
		}
		if closed {
			return incident.ErrClosed
		}
		_, err = tx.Exec(ctx, `UPDATE incidents SET position=ST_SetSRID(ST_MakePoint($3::float8,$4::float8),4326)::geography,
 accuracy_m=$5,position_at=$6,battery_pct=coalesce($7,battery_pct)
 WHERE id=$1 AND account_id=$2 AND (position_at IS NULL OR position_at<$6)`, id, account, r.Lon, r.Lat, r.Accuracy, r.At, r.Battery)
		return err
	})
}

// DeleteOld remove primeiro a telemetria e, depois, o registro encerrado.
func (p Incidents) DeleteOld(ctx context.Context) (int64, error) {
	_, err := deleteInBatches(ctx, p.Pool, deleteBatchSize, `UPDATE incidents SET position=NULL,accuracy_m=NULL,position_at=NULL,battery_pct=NULL
 WHERE id IN (SELECT id FROM incidents WHERE closed_at<=now()-interval '24 hours'
 AND (position IS NOT NULL OR battery_pct IS NOT NULL) LIMIT $1)`)
	if err != nil {
		return 0, err
	}
	return deleteInBatches(ctx, p.Pool, deleteBatchSize, `DELETE FROM incidents WHERE id IN
 (SELECT id FROM incidents WHERE closed_at<=now()-interval '30 days' LIMIT $1)`)
}
