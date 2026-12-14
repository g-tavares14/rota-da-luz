package postgres

import (
	"context"
	"errors"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

// Stamps grava o lote em uma transação por conta.
type Stamps struct {
	Pool         *pgxpool.Pool
	Certificates *Certificates
}

// Save serializa a revisão de lotes concorrentes da mesma conta.
func (s Stamps) Save(ctx context.Context, account uuid.UUID, items []stamp.Item) ([]stamp.Result, error) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	results := make([]stamp.Result, len(items))
	var approved string
	err := pgx.BeginFunc(ctx, s.Pool, func(tx pgx.Tx) error {
		now, err := lockAccount(ctx, tx, account)
		if err != nil {
			return err
		}
		var stamps, positions, requests []int
		for i, item := range items {
			if item.Type == stamp.CertificateRequest {
				requests = append(requests, i)
			} else if item.Position != nil {
				positions = append(positions, i)
			} else {
				stamps = append(stamps, i)
			}
		}
		batch := outboxBatch{tx: tx, account: account, now: now, items: items, results: results}
		if len(stamps) > 0 {
			if err := batch.save(ctx, insertStamps, stamps); err != nil {
				return err
			}
			if _, err := tx.Exec(ctx, reviewStamps, account); err != nil {
				return err
			}
		}
		if len(requests) > 0 {
			if s.Certificates == nil {
				return errors.New("certificados desligados")
			}
			if err := batch.save(ctx, insertCertificateRequests, requests, uuid.NewV7()); err != nil {
				return err
			}
		}
		if s.Certificates != nil && (len(stamps) > 0 || len(requests) > 0) {
			approved, err = refreshCertificate(ctx, tx, account)
			if err != nil {
				return err
			}
		}
		if len(positions) > 0 {
			return batch.save(ctx, insertPositions, positions)
		}
		return nil
	})
	if err == nil && approved != "" {
		// A confirmação é do lote, não do PDF. Uma falha aqui deixa o pedido
		// aprovado para nova tentativa na consulta do titular.
		id, _ := uuid.Parse(approved)
		_ = s.Certificates.Issue(ctx, id)
	}
	return results, err
}

func lockAccount(ctx context.Context, tx pgx.Tx, account uuid.UUID) (time.Time, error) {
	var now time.Time
	err := tx.QueryRow(ctx, "SELECT clock_timestamp() FROM (SELECT id FROM accounts WHERE id=$1 FOR UPDATE) locked", account).Scan(&now)
	return now, err
}

type outboxBatch struct {
	tx      pgx.Tx
	account uuid.UUID
	now     time.Time
	items   []stamp.Item
	results []stamp.Result
}

func (b outboxBatch) save(ctx context.Context, query string, indices []int, extra ...any) error {
	items := make([]stamp.Item, len(indices))
	for i, index := range indices {
		items[i] = b.items[index]
	}
	rows, err := b.tx.Query(ctx, query, append([]any{b.account, items, b.now}, extra...)...)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var n int
		var reason string
		if err := rows.Scan(&n, &reason); err != nil {
			return err
		}
		result := stamp.Result{ID: items[n-1].ID, Status: reason}
		if reason != "accepted" && reason != "duplicate" {
			result.Status = "rejected"
			result.Error = reason
		}
		b.results[indices[n-1]] = result
	}
	return rows.Err()
}

// A ordem no JSON desempata repetições dentro do pedido. A restrição única
// também protege contra uma disputa pelo mesmo UUID em duas contas.
const insertStamps = `
WITH incoming AS (
 SELECT n,(j->>'id')::uuid id,(j->>'recorded_at')::timestamptz at_time,
 j->'data' d FROM jsonb_array_elements($2::jsonb) WITH ORDINALITY AS batch(j,n)
), candidates AS (
 SELECT i.*,p.id point_id,(r.provisional OR p.provisional OR (d->>'provisional')::boolean
 OR r.version<>(d->>'version')::int) AS test,
 CASE WHEN old.account_id=$1 THEN 'duplicate'
 WHEN old.id IS NOT NULL THEN 'invalid_item'
 WHEN at_time < $3::timestamptz - interval '30 days' OR at_time > $3::timestamptz + interval '10 minutes' THEN 'invalid_recorded_at'
 WHEN p.id IS NULL THEN 'invalid_point'
 WHEN d->>'method'='gps' AND (d->>'distance_m')::float8>p.radius_m THEN 'outside_radius'
 END reason
 FROM incoming i LEFT JOIN routes r ON r.slug='rota-da-luz'
 LEFT JOIN stamp_points p ON p.route_id=r.id AND p.slug=d->>'point'
 LEFT JOIN stamps old ON old.id=i.id
), saved AS (
 INSERT INTO stamps(id,account_id,point_id,route_version,provisional,method,distance_m,accuracy_m,manual_code,recorded_at)
 SELECT id,$1,point_id,(d->>'version')::int,test,d->>'method',(d->>'distance_m')::float8,
 (d->>'accuracy_m')::float8,nullif(d->>'code',''),at_time FROM candidates WHERE reason IS NULL ORDER BY n
 ON CONFLICT DO NOTHING RETURNING id
)
SELECT n,coalesce(reason,CASE
 WHEN saved.id IS NOT NULL AND row_number() OVER (PARTITION BY c.id,reason ORDER BY n)=1 THEN 'accepted'
 WHEN saved.id IS NOT NULL OR EXISTS (SELECT 1 FROM stamps s WHERE s.account_id=$1 AND s.point_id=c.point_id AND s.provisional=c.test)
 OR EXISTS (SELECT 1 FROM candidates prev WHERE prev.point_id=c.point_id AND prev.test=c.test AND prev.n<c.n AND prev.reason IS NULL)
 THEN 'duplicate' ELSE 'invalid_item' END)
FROM candidates c LEFT JOIN saved ON saved.id=c.id ORDER BY n`

// Recalcula depois de cada lote, inclusive quando os carimbos chegam fora de ordem.
const reviewStamps = `
WITH ordered AS (
 SELECT s.id,s.method,p.route_m-lag(p.route_m) OVER w delta,
 extract(epoch FROM s.recorded_at-lag(s.recorded_at) OVER w) seconds,
 coalesce(s.accuracy_m>p.radius_m/2.0,false) imprecise,
 CASE WHEN f.travel_mode='bike' THEN 60 ELSE 12 END speed
 FROM stamps s JOIN stamp_points p ON s.point_id=p.id
 LEFT JOIN profiles f ON f.account_id=s.account_id WHERE s.account_id=$1
 WINDOW w AS (PARTITION BY s.provisional,p.route_id ORDER BY s.recorded_at,s.id)
), signals AS (
 SELECT id,method='manual' OR
 (coalesce((delta<0)::int+(abs(delta)*3.6>speed*seconds)::int,0)+imprecise::int>=2) flag
 FROM ordered
)
UPDATE stamps s SET needs_review=flag FROM signals WHERE s.id=signals.id AND s.needs_review<>flag`
