package postgres

import (
	"context"
	"encoding/json"
	"errors"
	"math"
	"slices"
	"strings"
	"time"
	"unicode/utf8"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Notices guarda os avisos públicos, sem identificar destinatários.
type Notices struct{ Pool *pgxpool.Pool }

// Notice é o pedido de publicação. O painel gera um UUID por pedido.
type Notice struct {
	ID                   uuid.UUID
	RouteVersion         int
	Stages               []int
	Kind, Title, Message string
	ExpiresAt            time.Time
}

// Publication distingue uma criação de uma repetição, inclusive após o fim.
type Publication struct {
	Created, Active bool
}

var (
	// ErrInvalidNotice indica conteúdo, etapas ou prazo inválidos.
	ErrInvalidNotice = errors.New("aviso inválido")
	// ErrNoticeConflict impede gravar por cima de uma alteração.
	ErrNoticeConflict = errors.New("versão da rota ou identificador do aviso em conflito")
)

func validNoticeText(s string, limit int) bool {
	return s != "" && !strings.ContainsRune(s, 0) && utf8.RuneCountInString(s) <= limit
}

func (n *Notice) normalize() bool {
	n.Title, n.Message = strings.TrimSpace(n.Title), strings.TrimSpace(n.Message)
	// A mesma precisão do timestamptz, independente do fuso da entrada.
	n.ExpiresAt = n.ExpiresAt.UTC().Truncate(time.Microsecond)
	if n.ID == uuid.Nil() || n.RouteVersion < 1 || n.RouteVersion > math.MaxInt32 ||
		!validNoticeText(n.Title, 80) || !validNoticeText(n.Message, 160) || n.ExpiresAt.IsZero() {
		return false
	}
	switch n.Kind {
	case "weather", "closure", "detour", "general":
	default:
		return false
	}
	n.Stages = slices.Clone(n.Stages)
	slices.Sort(n.Stages)
	if len(n.Stages) == 0 || n.Stages[0] < 1 || n.Stages[len(n.Stages)-1] > math.MaxInt16 {
		return false
	}
	return len(slices.Compact(n.Stages)) == len(n.Stages)
}

// Active lê a rota e todos os avisos em uma única visão do banco. A projeção
// é a mesma no painel e no app; nem o filtro nem a ordem dependem da pessoa.
func (s Notices) Active(ctx context.Context) (json.RawMessage, error) {
	var data json.RawMessage
	err := s.Pool.QueryRow(ctx, `
		SELECT json_build_object(
			'route_version', r.version,
			'stages', (SELECT coalesce(json_agg(json_build_object(
				'number', t.number, 'start_town', t.start_town, 'end_town', t.end_town)
				ORDER BY t.number), '[]') FROM stages t WHERE t.route_id = r.id),
			'notices', (SELECT coalesce(json_agg(json_build_object(
				'id', n.id, 'kind', n.kind, 'title', n.title, 'message', n.message,
				'stages', ARRAY(SELECT number FROM notice_stages WHERE notice_id = n.id ORDER BY number),
				'published_at', to_char(n.published_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
				'expires_at', to_char(n.expires_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'))
				ORDER BY n.published_at DESC, n.id), '[]')
				FROM stage_notices n
				WHERE n.route_id = r.id AND n.closed_at IS NULL AND n.expires_at > now()))
		FROM routes r WHERE r.slug = $1`, route.MainSlug).Scan(&data)
	return data, err
}

// Publish serializa as publicações da equipe com a edição e a importação da
// rota. As consultas públicas não adquirem essa trava.
func (s Notices) Publish(ctx context.Context, n Notice) (Publication, error) {
	if !n.normalize() {
		return Publication{}, ErrInvalidNotice
	}
	var result Publication
	err := pgx.BeginFunc(ctx, s.Pool, func(tx pgx.Tx) error {
		var err error
		result, err = n.publish(ctx, tx)
		return err
	})
	if err != nil {
		return Publication{}, err
	}
	return result, nil
}

func (n Notice) publish(ctx context.Context, tx pgx.Tx) (Publication, error) {
	var routeID int16
	var version int
	if err := tx.QueryRow(ctx, `SELECT id, version FROM routes WHERE slug = $1 FOR UPDATE`,
		route.MainSlug).Scan(&routeID, &version); err != nil {
		return Publication{}, err
	}
	// Repetição vem antes da versão e do prazo: uma resposta perdida
	// não autoriza publicar de novo nem reabrir um aviso.
	var same, closed bool
	err := tx.QueryRow(ctx, `
	SELECT (route_version, kind, title, message, expires_at) = ($2, $3, $4, $5, $6)
	       AND ARRAY(SELECT number FROM notice_stages WHERE notice_id = $1 ORDER BY number) = $7::smallint[],
	       closed_at IS NOT NULL
	FROM stage_notices WHERE id = $1 FOR UPDATE`,
		n.ID, n.RouteVersion, n.Kind, n.Title, n.Message, n.ExpiresAt, n.Stages).Scan(&same, &closed)
	creating := errors.Is(err, pgx.ErrNoRows)
	if err != nil && !creating {
		return Publication{}, err
	}
	if (creating && version != n.RouteVersion) || (!creating && !same) {
		return Publication{}, ErrNoticeConflict
	}
	var now time.Time
	if err := tx.QueryRow(ctx, "SELECT clock_timestamp()").Scan(&now); err != nil {
		return Publication{}, err
	}
	if !creating {
		return Publication{Active: !closed && now.Before(n.ExpiresAt)}, nil
	}
	return Publication{Created: true, Active: true}, n.insert(ctx, tx, routeID, now)
}

func validNoticeExpiry(now, expiry time.Time) bool {
	return expiry.After(now) && !expiry.After(now.Add(7*24*time.Hour))
}

func (n Notice) insert(ctx context.Context, tx pgx.Tx, routeID int16, now time.Time) error {
	if !validNoticeExpiry(now, n.ExpiresAt) {
		return ErrInvalidNotice
	}
	_, err := tx.Exec(ctx, `
		INSERT INTO stage_notices (id, route_id, route_version, kind, title, message, published_at, expires_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
		n.ID, routeID, n.RouteVersion, n.Kind, n.Title, n.Message, now, n.ExpiresAt)
	if err != nil {
		return err
	}
	tag, err := tx.Exec(ctx, `
		INSERT INTO notice_stages (notice_id, number, start_town, end_town)
		SELECT $1, number, start_town, end_town FROM stages
		WHERE route_id = $2 AND number = ANY($3::smallint[])`, n.ID, routeID, n.Stages)
	if err == nil && tag.RowsAffected() != int64(len(n.Stages)) {
		// Uma etapa inexistente desfaz a publicação inteira.
		return ErrInvalidNotice
	}
	return err
}

// Close não reinicia o prazo de retenção ao repetir um encerramento.
func (s Notices) Close(ctx context.Context, id uuid.UUID) error {
	var found uuid.UUID
	return s.Pool.QueryRow(ctx, `
		WITH item AS (
			SELECT id, closed_at, expires_at FROM stage_notices WHERE id = $1 FOR UPDATE
		), closed AS (
			UPDATE stage_notices n SET closed_at = clock_timestamp()
			FROM item WHERE n.id = item.id AND item.closed_at IS NULL AND item.expires_at > clock_timestamp()
		)
		SELECT id FROM item`, id).Scan(&found)
}

// closeChangedNotices roda depois de recriar as etapas, ainda na importação.
// Uma única identidade divergente encerra todo o aviso, mesmo se uma próxima
// importação restaurar a etapa anterior.
func closeChangedNotices(ctx context.Context, tx pgx.Tx, routeID int16) error {
	_, err := tx.Exec(ctx, `
		UPDATE stage_notices n SET closed_at = clock_timestamp()
		WHERE n.route_id = $1 AND n.closed_at IS NULL AND n.expires_at > clock_timestamp()
		AND EXISTS (
			SELECT FROM notice_stages t WHERE t.notice_id = n.id AND NOT EXISTS (
				SELECT FROM stages s WHERE s.route_id = n.route_id AND s.number = t.number
				AND s.start_town = t.start_town AND s.end_town = t.end_town
			)
		)`, routeID)
	return err
}

// DeleteOld remove o aviso e as etapas sete dias após o término efetivo.
func (s Notices) DeleteOld(ctx context.Context) (int64, error) {
	return deleteInBatches(ctx, s.Pool, deleteBatchSize, `
		DELETE FROM stage_notices WHERE id IN (
			SELECT id FROM stage_notices WHERE least(expires_at, closed_at) <= now() - interval '168 hours'
			LIMIT $1
		)`)
}
