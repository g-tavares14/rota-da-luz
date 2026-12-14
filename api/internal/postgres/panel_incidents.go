package postgres

import (
	"context"
	"encoding/json"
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
// Nunca usa posição da caminhada nem copia o perfil para a ocorrência.
func (p Panel) ActiveIncident(ctx context.Context, id uuid.UUID) (json.RawMessage, error) {
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `SELECT row_to_json(a) FROM (
 SELECT i.id,i.recorded_at,i.received_at,i.status,i.acknowledged_at,u.name AS owner,
 p.full_name AS name,a.phone,p.travel_mode AS mode,p.emergency_name,p.emergency_phone,
 i.battery_pct,i.position_at,i.accuracy_m,ST_Y(i.position::geometry) AS lat,ST_X(i.position::geometry) AS lon,
 CASE WHEN i.contact_status='pending' AND i.received_at<now()-interval '30 seconds'
 THEN 'failed' ELSE i.contact_status END AS contact_status,
 (SELECT provisional FROM routes WHERE slug=$2) AS provisional
 FROM incidents i JOIN accounts a ON a.id=i.account_id
 LEFT JOIN profiles p ON p.account_id=i.account_id
 LEFT JOIN panel_users u ON u.id=i.acknowledged_by
 WHERE i.id=$1 AND i.closed_at IS NULL) a`, id, route.MainSlug).Scan(&data)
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
	return p.Pool.QueryRow(ctx, `UPDATE incidents SET status='closed',closed_by=$2,close_reason=$3,
 closed_at=clock_timestamp() WHERE id=$1 AND status='acknowledged' RETURNING id`, id, user, reason).Scan(&closed)
}
