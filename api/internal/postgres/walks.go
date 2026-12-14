package postgres

import (
	"context"
	"errors"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// A conta já está travada por Save. Processar o lote inteiro em uma consulta,
// sem gravar uma trilha intermediária. A primeira versão de cada UUID vale;
// entre leituras distintas só a mais recente elegível interessa.
const insertPositions = `
WITH incoming AS (
 SELECT n,(j->>'id')::uuid id,(j->>'recorded_at')::timestamptz at_time,
 (j->'position'->>'walk_id')::uuid walk_id,
 (j->'position'->>'lat')::float8 lat,(j->'position'->>'lon')::float8 lon,
 (j->'position'->>'accuracy_m')::float8 accuracy
 FROM jsonb_array_elements($2::jsonb) WITH ORDINALITY AS batch(j,n)
), checked AS (
 SELECT i.*, CASE
 WHEN receipt.account_id=$1 THEN 'duplicate'
 WHEN receipt.id IS NOT NULL OR NOT a.profile_complete OR r.id IS NULL OR r.provisional
   OR i.accuracy > r.off_route_m / 2.0 THEN 'invalid_item'
 WHEN stopped.walk_id IS NOT NULL THEN 'walk_closed'
 WHEN i.at_time <= $3::timestamptz-interval '10 minutes' OR i.at_time > $3
   OR i.at_time <= prev.recorded_at
   OR (i.walk_id=prev.walk_id AND i.at_time < prev.recorded_at+interval '5 minutes')
   THEN 'invalid_recorded_at'
 END reason
 FROM incoming i JOIN accounts a ON a.id=$1
 LEFT JOIN routes r ON r.slug='rota-da-luz'
 LEFT JOIN walk_receipts receipt ON receipt.id=i.id
 LEFT JOIN walk_positions prev ON prev.account_id=a.id
 LEFT JOIN walk_ends stopped ON stopped.account_id=a.id AND stopped.walk_id=i.walk_id
), candidate AS (
 SELECT * FROM (
  SELECT DISTINCT ON(id) * FROM checked WHERE reason IS NULL ORDER BY id,n
 ) d ORDER BY at_time DESC,n LIMIT 1
), receipt AS (
 INSERT INTO walk_receipts(id,account_id,expires_at)
 SELECT id,$1,$3::timestamptz+interval '10 minutes' FROM candidate
 ON CONFLICT DO NOTHING RETURNING id
), saved AS (
 INSERT INTO walk_positions(account_id,walk_id,recorded_at,received_at,position,accuracy_m)
 SELECT $1,walk_id,at_time,$3,ST_SetSRID(ST_MakePoint(lon,lat),4326)::geography,accuracy
 FROM candidate JOIN receipt USING(id)
 ON CONFLICT(account_id) DO UPDATE SET walk_id=excluded.walk_id,recorded_at=excluded.recorded_at,
 received_at=excluded.received_at,position=excluded.position,accuracy_m=excluded.accuracy_m
)
SELECT c.n,coalesce(c.reason,CASE WHEN win.id IS NULL THEN 'invalid_recorded_at'
 WHEN receipt.id IS NULL THEN 'invalid_item' WHEN c.n=win.n THEN 'accepted' ELSE 'duplicate' END)
FROM checked c LEFT JOIN candidate win ON win.id=c.id LEFT JOIN receipt ON receipt.id=c.id`

// EndWalk limita o fim à conta autenticada. O marcador também bloqueia o
// primeiro pedido se a conexão só o entregar depois do encerramento.
func (s Stamps) EndWalk(ctx context.Context, account, walk uuid.UUID) error {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	return pgx.BeginFunc(ctx, s.Pool, func(tx pgx.Tx) error {
		now, err := lockAccount(ctx, tx, account)
		if err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `INSERT INTO walk_ends(account_id,walk_id,ended_at)
 VALUES ($1,$2,$3) ON CONFLICT DO NOTHING`, account, walk, now)
		return err
	})
}

// Walks remove as leituras e chaves técnicas na rotina horária já existente.
type Walks struct{ Pool *pgxpool.Pool }

// DeleteOld não apaga uma leitura atualizada enquanto a limpeza aguardava a trava.
// A autorização de leitura é verificada na própria consulta, sem depender desta tarefa.
func (w Walks) DeleteOld(ctx context.Context) (int64, error) {
	ctx, cancel := context.WithTimeout(ctx, time.Minute)
	defer cancel()
	var total int64
	for _, query := range []string{
		`DELETE FROM walk_positions WHERE ctid IN (
     SELECT p.ctid FROM walk_positions p WHERE p.recorded_at<=now()-interval '10 minutes'
      OR EXISTS (SELECT 1 FROM walk_ends e WHERE e.account_id=p.account_id AND e.walk_id=p.walk_id)
     LIMIT $1 FOR UPDATE)`,
		`UPDATE incidents SET walk_id=NULL WHERE ctid IN (
     SELECT i.ctid FROM incidents i WHERE i.walk_id IS NOT NULL AND
     (i.closed_at IS NOT NULL OR EXISTS (SELECT 1 FROM walk_ends e WHERE e.account_id=i.account_id AND e.walk_id=i.walk_id)
      OR (i.received_at<=now()-interval '10 minutes' AND
       NOT EXISTS (SELECT 1 FROM walk_positions p WHERE p.account_id=i.account_id AND p.walk_id=i.walk_id
       AND p.recorded_at>now()-interval '10 minutes')))
     LIMIT $1 FOR UPDATE)`,
		`DELETE FROM walk_receipts WHERE ctid IN (SELECT ctid FROM walk_receipts WHERE expires_at<=now() LIMIT $1)`,
		`DELETE FROM walk_ends WHERE ctid IN (SELECT ctid FROM walk_ends WHERE ended_at<=now()-interval '10 minutes' LIMIT $1)`,
	} {
		n, err := deleteInBatches(ctx, w.Pool, deleteBatchSize, query)
		total += n
		if err != nil {
			return total, errors.New("falha ao limpar dados de caminhada")
		}
	}
	return total, nil
}
