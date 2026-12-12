package postgres

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// PackageVersion devolve a versão atual da rota slug, ou
// route.ErrRouteNotFound. É a única leitura do banco num pedido do pacote
// offline que já está no cache (docs/pacote-offline/README.md, seção 5).
func (r *Routes) PackageVersion(ctx context.Context, slug string) (int, error) {
	var version int
	err := r.pool.QueryRow(ctx, `SELECT version FROM routes WHERE slug = $1`, slug).Scan(&version)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, route.ErrRouteNotFound
	}
	if err != nil {
		return 0, fmt.Errorf("postgres: ler a versão da rota: %w", err)
	}
	return version, nil
}

// Package lê tudo o que vai no pacote offline da rota slug numa transação só
// de leitura em REPEATABLE READ: a rota com a linha, as etapas, os pontos de
// carimbo e os apoios saem da mesma versão, mesmo com um import-route no
// meio. A ordem é sempre a mesma (seção 3 da especificação do pacote).
func (r *Routes) Package(ctx context.Context, slug string) (route.Package, error) {
	var pkg route.Package
	opts := pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}
	err := pgx.BeginTxFunc(ctx, r.pool, opts, func(tx pgx.Tx) error {
		routeID, err := readPackageRoute(ctx, tx, slug, &pkg.Route)
		if err != nil {
			return err
		}
		if pkg.Stages, err = readPackageStages(ctx, tx, routeID); err != nil {
			return err
		}
		if pkg.StampPoints, err = readPackageStampPoints(ctx, tx, routeID); err != nil {
			return err
		}
		pkg.POIs, err = readPackagePOIs(ctx, tx, routeID)
		return err
	})
	if errors.Is(err, route.ErrRouteNotFound) {
		return route.Package{}, err
	}
	if err != nil {
		return route.Package{}, fmt.Errorf("postgres: ler o pacote da rota: %w", err)
	}
	return pkg, nil
}

// readPackageRoute lê a rota e os pontos da linha, na ordem, com a altitude.
func readPackageRoute(ctx context.Context, tx pgx.Tx, slug string, out *route.PackageRoute) (int16, error) {
	var id int16
	var lats, lons, eles []float64
	err := tx.QueryRow(ctx, `
		SELECT r.id, r.slug, r.name, r.version, r.provisional, r.length_m, r.off_route_m,
		       l.lats, l.lons, l.eles
		FROM routes AS r,
		     LATERAL (
		         SELECT array_agg(ST_Y(d.geom) ORDER BY d.path) AS lats,
		                array_agg(ST_X(d.geom) ORDER BY d.path) AS lons,
		                array_agg(ST_Z(d.geom) ORDER BY d.path) AS eles
		         FROM ST_DumpPoints(r.geog::geometry) AS d
		     ) AS l
		WHERE r.slug = $1`, slug,
	).Scan(&id, &out.Slug, &out.Name, &out.Version, &out.Provisional, &out.LengthM, &out.OffRouteM, &lats, &lons, &eles)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, route.ErrRouteNotFound
	}
	if err != nil {
		return 0, fmt.Errorf("ler a rota: %w", err)
	}
	out.Points = make([]route.Point, len(lats))
	for i := range lats {
		out.Points[i] = route.Point{Lat: lats[i], Lon: lons[i], Ele: eles[i]}
	}
	return id, nil
}

func readPackageStages(ctx context.Context, tx pgx.Tx, routeID int16) ([]route.PackageStage, error) {
	rows, err := tx.Query(ctx, `
		SELECT number, start_town, end_town, start_m, end_m, ascent_m, min_alt_m, max_alt_m, note
		FROM stages WHERE route_id = $1 ORDER BY number`, routeID)
	if err != nil {
		return nil, fmt.Errorf("ler as etapas: %w", err)
	}
	stages, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (route.PackageStage, error) {
		var s route.PackageStage
		err := row.Scan(&s.Number, &s.StartTown, &s.EndTown, &s.StartM, &s.EndM, &s.AscentM, &s.MinAltM, &s.MaxAltM, &s.Note)
		return s, err
	})
	if err != nil {
		return nil, fmt.Errorf("ler as etapas: %w", err)
	}
	return stages, nil
}

func readPackageStampPoints(ctx context.Context, tx pgx.Tx, routeID int16) ([]route.PackageStampPoint, error) {
	rows, err := tx.Query(ctx, `
		SELECT id::text, slug, town, name, seal_label, ST_Y(geog::geometry), ST_X(geog::geometry),
		       radius_m, route_m, is_final, provisional
		FROM stamp_points WHERE route_id = $1 ORDER BY route_m, slug`, routeID)
	if err != nil {
		return nil, fmt.Errorf("ler os pontos de carimbo: %w", err)
	}
	points, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (route.PackageStampPoint, error) {
		var p route.PackageStampPoint
		err := row.Scan(&p.ID, &p.Slug, &p.Town, &p.Name, &p.SealLabel, &p.Lat, &p.Lon,
			&p.RadiusM, &p.RouteM, &p.IsFinal, &p.Provisional)
		return p, err
	})
	if err != nil {
		return nil, fmt.Errorf("ler os pontos de carimbo: %w", err)
	}
	return points, nil
}

func readPackagePOIs(ctx context.Context, tx pgx.Tx, routeID int16) ([]route.PackagePOI, error) {
	rows, err := tx.Query(ctx, `
		SELECT id::text, kind, name, description, phone, ST_Y(geog::geometry), ST_X(geog::geometry),
		       route_m, provisional
		FROM pois WHERE route_id = $1 ORDER BY route_m, id`, routeID)
	if err != nil {
		return nil, fmt.Errorf("ler os apoios: %w", err)
	}
	pois, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (route.PackagePOI, error) {
		var p route.PackagePOI
		err := row.Scan(&p.ID, &p.Kind, &p.Name, &p.Description, &p.Phone, &p.Lat, &p.Lon, &p.RouteM, &p.Provisional)
		return p, err
	})
	if err != nil {
		return nil, fmt.Errorf("ler os apoios: %w", err)
	}
	return pois, nil
}
