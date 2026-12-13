package postgres

import (
	"context"
	"encoding/json"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/jackc/pgx/v5"
)

// Overview calcula os totais no mesmo retrato do banco. A decisão humana
// prevalece mesmo se um lote atrasado recalcular o sinal automático.
func (p Panel) Overview(ctx context.Context) (json.RawMessage, error) {
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `SELECT json_build_object(
 'pilgrims',(SELECT count(*) FROM profiles),
 'points',(SELECT count(*) FROM stamp_points p JOIN routes r ON r.id=p.route_id WHERE r.slug=$1),
 'pending',count(*) FILTER(WHERE s.needs_review AND d.stamp_id IS NULL),
 'approved',count(*) FILTER(WHERE d.decision='approved'),
 'rejected',count(*) FILTER(WHERE d.decision='rejected'),
 'official',count(*) FILTER(WHERE NOT s.provisional AND coalesce(d.decision='approved',NOT s.needs_review)),
 'tests',count(*) FILTER(WHERE s.provisional))
 FROM stamps s LEFT JOIN stamp_reviews d ON d.stamp_id=s.id`, route.MainSlug).Scan(&data)
	return data, err
}

// Filtro literal, desempate por conta e regras de contagem são os mesmos
// para a lista e para o CSV. A lista limita os perfis antes dos joins.
const matchingProfiles = `SELECT account_id,full_name AS name,travel_mode AS mode,created_at
 FROM profiles WHERE strpos(lower(full_name),lower($1))>0`

const pilgrimTotals = `SELECT p.account_id AS id,p.name,p.mode,p.created_at,
 count(s.id) FILTER(WHERE NOT s.provisional AND coalesce(d.decision='approved',NOT s.needs_review)) AS official,
 count(s.id) FILTER(WHERE s.provisional) AS tests
 FROM page p LEFT JOIN stamps s ON s.account_id=p.account_id LEFT JOIN stamp_reviews d ON d.stamp_id=s.id
 GROUP BY p.account_id,p.name,p.mode,p.created_at`

// Pilgrims omite contatos, documentos e dados de saúde.
func (p Panel) Pilgrims(ctx context.Context, search string, offset int) (json.RawMessage, error) {
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `WITH page AS (`+matchingProfiles+`
 ORDER BY name,account_id LIMIT 101 OFFSET $2)
 SELECT coalesce(json_agg(row_to_json(a) ORDER BY a.name,a.id),'[]') FROM (`+pilgrimTotals+`) a`, search, offset).Scan(&data)
	return data, err
}

// PilgrimExport contém apenas os campos permitidos no arquivo da equipe.
type PilgrimExport struct {
	Name, Mode      string
	CreatedAt       time.Time
	Official, Tests int64
}

// ExportPilgrims lê todas as linhas no snapshot de um único SELECT, sem
// materializar a lista em Go nem abrir uma consulta a cada página.
func (p Panel) ExportPilgrims(ctx context.Context, search string, emit func(PilgrimExport) error) error {
	rows, err := p.Pool.Query(ctx, `WITH page AS (`+matchingProfiles+`)
 SELECT name,mode,created_at,official,tests FROM (`+pilgrimTotals+`) a ORDER BY name,id`, search)
	if err != nil {
		return err
	}
	var item PilgrimExport
	_, err = pgx.ForEachRow(rows, []any{&item.Name, &item.Mode, &item.CreatedAt, &item.Official, &item.Tests}, func() error {
		return emit(item)
	})
	return err
}

// Points inclui a versão usada pelo formulário para evitar sobrescritas.
func (p Panel) Points(ctx context.Context) (json.RawMessage, error) {
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `SELECT coalesce(json_agg(json_build_object('id',p.id,'town',p.town,'name',p.name,
 'lat',ST_Y(p.geog::geometry),'lon',ST_X(p.geog::geometry),'radius',p.radius_m,'version',r.version,
 'provisional',p.provisional OR r.provisional) ORDER BY p.route_m,p.slug),'[]')
 FROM stamp_points p JOIN routes r ON r.id=p.route_id WHERE r.slug=$1`, route.MainSlug).Scan(&data)
	return data, err
}

// EditPoint bloqueia a rota antes de alterar a posição e a versão do pacote.
func (p Panel) EditPoint(ctx context.Context, id uuid.UUID, version, radius int, lat, lon float64) error {
	return pgx.BeginFunc(ctx, p.Pool, func(tx pgx.Tx) error {
		var routeID int16
		err := tx.QueryRow(ctx, "SELECT id FROM routes WHERE slug=$1 AND version=$2 FOR UPDATE", route.MainSlug, version).Scan(&routeID)
		if err != nil {
			return err
		}
		tag, err := tx.Exec(ctx, `WITH pos AS (SELECT ST_SetSRID(ST_MakePoint($3,$4),4326)::geography AS g)
 UPDATE stamp_points p SET geog=pos.g,radius_m=$5,updated_at=now(),
 route_m=round(ST_LineLocatePoint(r.geog,pos.g)*r.length_m)::int
 FROM routes r,pos WHERE r.id=$1 AND p.route_id=r.id AND p.id=$2 AND ST_DWithin(r.geog,pos.g,500)`, routeID, id, lon, lat, radius)
		if err != nil {
			return err
		}
		if tag.RowsAffected() != 1 {
			return pgx.ErrNoRows
		}
		_, err = tx.Exec(ctx, "UPDATE routes SET version=version+1,updated_at=now() WHERE id=$1", routeID)
		return err
	})
}

// Reviews devolve os elementos para a decisão, sem expor dados de contato.
func (p Panel) Reviews(ctx context.Context) (json.RawMessage, error) {
	var data json.RawMessage
	err := p.Pool.QueryRow(ctx, `SELECT coalesce(json_agg(row_to_json(a) ORDER BY a.recorded_at,a.id),'[]') FROM (
 SELECT s.id,f.full_name AS name,p.town,s.method,s.manual_code,s.accuracy_m,s.distance_m,s.recorded_at,s.provisional,
 f.travel_mode AS mode,p.radius_m,prev.town AS previous,prev.recorded_at AS previous_at,p.route_m-prev.route_m AS delta
 FROM stamps s JOIN stamp_points p ON p.id=s.point_id LEFT JOIN profiles f ON f.account_id=s.account_id
 LEFT JOIN LATERAL (SELECT x.recorded_at,q.town,q.route_m FROM stamps x JOIN stamp_points q ON x.point_id=q.id
 WHERE x.account_id=s.account_id AND x.provisional=s.provisional AND q.route_id=p.route_id
 AND (x.recorded_at,x.id)<(s.recorded_at,s.id) ORDER BY x.recorded_at DESC,x.id DESC LIMIT 1) prev ON true
 WHERE s.needs_review AND NOT EXISTS(SELECT FROM stamp_reviews d WHERE d.stamp_id=s.id)
 ORDER BY s.recorded_at,s.id LIMIT 100) a`).Scan(&data)
	return data, err
}

// Decide registra uma decisão única, com autoria e motivo.
func (p Panel) Decide(ctx context.Context, id, user uuid.UUID, decision, reason string) error {
	tag, err := p.Pool.Exec(ctx, `INSERT INTO stamp_reviews(stamp_id,panel_user_id,decision,reason)
 SELECT id,$2,$3,$4 FROM stamps WHERE id=$1 AND needs_review FOR UPDATE ON CONFLICT DO NOTHING`, id, user, decision, reason)
	if err == nil && tag.RowsAffected() == 0 {
		return pgx.ErrNoRows
	}
	return err
}
