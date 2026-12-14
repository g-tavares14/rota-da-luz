package postgres

import (
	"context"
	"encoding/json"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// ActiveIncidents não retorna o perfil, o contato ou a posição do peregrino.
func (p Panel) ActiveIncidents(ctx context.Context) (json.RawMessage, error) {
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `SELECT coalesce(json_agg(row_to_json(a) ORDER BY a.received_at,a.id),'[]') FROM (
 SELECT i.id,i.received_at,i.status,u.name AS owner
 FROM incidents i LEFT JOIN panel_users u ON i.acknowledged_by=u.id
 WHERE i.closed_at IS NULL) a`).Scan(&data)
	return data, err
}

// ActiveIncident consulta o perfil somente no detalhe de um atendimento ativo.
// Só quem assumiu vê a leitura opcional da caminhada vinculada à abertura.
func (p Panel) ActiveIncident(ctx context.Context, id, user uuid.UUID) (json.RawMessage, error) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `SELECT row_to_json(a) FROM (
 SELECT i.id,i.recorded_at,i.received_at,i.status,i.acknowledged_at,u.name AS owner,
 p.full_name AS name,a.phone,p.travel_mode AS mode,p.emergency_name,p.emergency_phone,
 i.battery_pct,i.position_at,i.accuracy_m,ST_Y(i.position::geometry) AS lat,ST_X(i.position::geometry) AS lon,
 CASE WHEN i.contact_status='pending' AND i.received_at<now()-interval '30 seconds'
 THEN 'failed' ELSE i.contact_status END AS contact_status,
 r.provisional,
 CASE WHEN w.account_id IS NOT NULL THEN json_build_object(
 'lat',ST_Y(w.position::geometry),'lon',ST_X(w.position::geometry),'accuracy_m',w.accuracy_m,
 'recorded_at',w.recorded_at,'age_s',ceil(extract(epoch FROM clock_timestamp()-w.recorded_at)))
 END AS walk_position
 FROM incidents i JOIN accounts a ON a.id=i.account_id
 LEFT JOIN profiles p ON p.account_id=i.account_id
 LEFT JOIN panel_users u ON u.id=i.acknowledged_by
 LEFT JOIN routes r ON r.slug=$2
 LEFT JOIN walk_positions w ON w.account_id=i.account_id AND w.walk_id=i.walk_id
 AND NOT r.provisional AND a.profile_complete
 AND i.status='acknowledged' AND i.acknowledged_by=$3
 AND w.recorded_at>clock_timestamp()-interval '10 minutes'
 AND NOT EXISTS(SELECT 1 FROM walk_ends e WHERE e.account_id=w.account_id AND e.walk_id=w.walk_id)
 WHERE i.id=$1 AND i.closed_at IS NULL) a`, id, route.MainSlug, user).Scan(&data)
	return data, err
}

// AcknowledgeIncident só permite um vencedor, mesmo entre instâncias da API.
func (p Panel) AcknowledgeIncident(ctx context.Context, id, user uuid.UUID) error {
	var assigned uuid.UUID
	return p.Pool.QueryRow(ctx, `UPDATE incidents SET status='acknowledged',acknowledged_by=$2,
 acknowledged_at=clock_timestamp() WHERE id=$1 AND status='open' RETURNING id`, id, user).Scan(&assigned)
}

// CloseIncident registra quem encerrou, sem apagar o responsável pelo aceite.
func (p Panel) CloseIncident(ctx context.Context, id, user uuid.UUID, reason string) error {
	var closed uuid.UUID
	return p.Pool.QueryRow(ctx, `UPDATE incidents SET status='closed',walk_id=NULL,closed_by=$2,close_reason=$3,
 closed_at=clock_timestamp() WHERE id=$1 AND status='acknowledged' RETURNING id`, id, user, reason).Scan(&closed)
}
