package postgres

import (
	"context"
	"errors"
	"strings"
	"testing"
	"uuid"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"

	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

// Testes da migração da rota (docs/rota/README.md, seções 3 e 9): ela aplica
// e reverte, e o próprio banco recusa os dados que quebram o modelo.

// routeMigration é a versão da migração que cria as tabelas da rota.
const routeMigration = 9

var routeTables = []string{"routes", "stages", "stamp_points", "pois"}

// Códigos de erro do PostgreSQL que os testes esperam.
const (
	sqlStateCheck        = "23514"
	sqlStateUnique       = "23505"
	sqlStateNotNull      = "23502"
	sqlStateForeignKey   = "23503"
	sqlStateInvalidParam = "22023"
)

// Linha de teste com altitude, da Estação Estudantes ao Santuário.
const testRouteLine = "SRID=4326;LINESTRING Z (-46.1881 -23.5229 742, -45.6622 -23.3864 640, -45.2342 -22.8513 545)"

func tableExists(t *testing.T, pool *pgxpool.Pool, table string) bool {
	t.Helper()
	var exists bool
	if err := pool.QueryRow(context.Background(), "SELECT to_regclass($1) IS NOT NULL", table).Scan(&exists); err != nil {
		t.Fatalf("procurar a tabela %s: %v", table, err)
	}
	return exists
}

func TestRouteMigrationRevertsAndReapplies(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()

	db := stdlib.OpenDBFromPool(pool)
	defer db.Close()
	provider, err := goose.NewProvider(goose.DialectPostgres, db, migrations.FS)
	if err != nil {
		t.Fatalf("goose: %v", err)
	}

	// Com dados, para o Down provar que apaga na ordem certa das chaves.
	insertTestRoute(t, pool)

	if _, err := provider.DownTo(ctx, routeMigration-1); err != nil {
		t.Fatalf("reverter a migração da rota: %v", err)
	}
	for _, table := range routeTables {
		if tableExists(t, pool, table) {
			t.Errorf("%s continua existindo depois de reverter", table)
		}
	}
	// As tabelas das migrações anteriores ficam.
	if !tableExists(t, pool, "profiles") {
		t.Error("reverter a rota não pode apagar profiles")
	}

	if _, err := provider.Up(ctx); err != nil {
		t.Fatalf("aplicar de novo: %v", err)
	}
	for _, table := range routeTables {
		if !tableExists(t, pool, table) {
			t.Errorf("%s não voltou depois de aplicar de novo", table)
		}
	}
}

// insertTestRoute grava uma rota válida com uma etapa, a chegada (is_final)
// e um apoio, e devolve o id da rota.
func insertTestRoute(t *testing.T, pool *pgxpool.Pool) int16 {
	t.Helper()
	ctx := context.Background()
	var routeID int16
	err := pool.QueryRow(ctx, `
		INSERT INTO routes (slug, name, geog, length_m, off_route_m, provisional, source_file, source_sha256)
		VALUES ('rota-da-luz', 'Rota da Luz', $1, 150000, 300, true, 'provisoria.gpx', $2)
		RETURNING id`, testRouteLine, strings.Repeat("ab", 32)).Scan(&routeID)
	if err != nil {
		t.Fatalf("gravar a rota: %v", err)
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO stages (route_id, number, start_town, end_town, start_m, end_m, ascent_m, min_alt_m, max_alt_m)
		VALUES ($1, 1, 'Mogi das Cruzes', 'Aparecida', 0, 150000, 900, 540, 870)`, routeID); err != nil {
		t.Fatalf("gravar a etapa: %v", err)
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO stamp_points (id, route_id, slug, town, name, geog, radius_m, route_m, is_final, provisional)
		VALUES ($1, $2, 'aparecida', 'Aparecida', 'Santuário de Aparecida',
		        'SRID=4326;POINT(-45.2342 -22.8513)', 300, 150000, true, true)`,
		uuid.NewV4(), routeID); err != nil {
		t.Fatalf("gravar o ponto de carimbo: %v", err)
	}
	if _, err := pool.Exec(ctx, `
		INSERT INTO pois (id, route_id, kind, name, description, geog, route_m, provisional)
		VALUES ($1, $2, 'health', 'Atendimento de saúde', 'Local aproximado. Em emergência, ligue 192.',
		        'SRID=4326;POINT(-45.2352 -22.8513)', 150000, true)`,
		uuid.NewV4(), routeID); err != nil {
		t.Fatalf("gravar o apoio: %v", err)
	}
	return routeID
}

func TestRouteSchemaRejectsInvalidData(t *testing.T) {
	pool := testPool(t)
	routeID := insertTestRoute(t, pool)

	stamp := `INSERT INTO stamp_points (id, route_id, slug, town, name, geog, radius_m, route_m, is_final, provisional)
		VALUES ($1, $2, $3, 'Paraibuna', 'Centro de Paraibuna', 'SRID=4326;POINT(-45.6622 -23.3864)', $4, 87000, $5, true)`
	poi := `INSERT INTO pois (id, route_id, kind, name, geog, route_m, provisional)
		VALUES ($1, $2, $3, 'Água no centro', 'SRID=4326;POINT(-45.6622 -23.3854)', 87000, true)`
	stage := `INSERT INTO stages (route_id, number, start_town, end_town, start_m, end_m, ascent_m, min_alt_m, max_alt_m)
		VALUES ($1, 2, 'Paraibuna', 'Redenção da Serra', $2, $3, 280, 640, 870)`
	route := `INSERT INTO routes (slug, name, geog, length_m, off_route_m, provisional, source_file, source_sha256)
		VALUES ('outra-rota', 'Outra rota', $1, 1000, $2, true, 'outra.gpx', $3)`
	sha := strings.Repeat("cd", 32)

	cases := []struct {
		name  string
		sql   string
		args  []any
		state string
	}{
		{"raio abaixo de 30 m", stamp, []any{uuid.NewV4(), routeID, "paraibuna", 29, false}, sqlStateCheck},
		{"raio acima de 1000 m", stamp, []any{uuid.NewV4(), routeID, "paraibuna", 1001, false}, sqlStateCheck},
		{"duas chegadas na mesma rota", stamp, []any{uuid.NewV4(), routeID, "paraibuna", 300, true}, sqlStateUnique},
		{"slug repetido na rota", stamp, []any{uuid.NewV4(), routeID, "aparecida", 300, false}, sqlStateUnique},
		{"slug fora do formato", stamp, []any{uuid.NewV4(), routeID, "Paraibuna", 300, false}, sqlStateCheck},
		{"tipo de apoio desconhecido", poi, []any{uuid.NewV4(), routeID, "shop"}, sqlStateCheck},
		{"etapa que termina onde começa", stage, []any{routeID, 87000, 87000}, sqlStateCheck},
		{"etapa que termina antes de começar", stage, []any{routeID, 114000, 87000}, sqlStateCheck},
		{"fora da rota abaixo de 30 m", route, []any{testRouteLine, 29, sha}, sqlStateCheck},
		{"linha sem altitude", route, []any{"SRID=4326;LINESTRING(-46.1881 -23.5229, -45.2342 -22.8513)", 300, sha}, sqlStateInvalidParam},
		{"ponto no lugar da linha", route, []any{"SRID=4326;POINTZ(-46.1881 -23.5229 742)", 300, sha}, sqlStateInvalidParam},
		{
			"rota sem dizer se é provisória",
			`INSERT INTO routes (slug, name, geog, length_m, off_route_m, source_file, source_sha256)
			 VALUES ('outra-rota', 'Outra rota', $1, 1000, 300, 'outra.gpx', $2)`,
			[]any{testRouteLine, sha}, sqlStateNotNull,
		},
		{
			"apoio sem dizer se é provisório",
			`INSERT INTO pois (id, route_id, kind, name, geog, route_m)
			 VALUES ($1, $2, 'water', 'Água', 'SRID=4326;POINT(-45.6622 -23.3854)', 87000)`,
			[]any{uuid.NewV4(), routeID}, sqlStateNotNull,
		},
		{
			"telefone fora do E.164",
			`INSERT INTO pois (id, route_id, kind, name, phone, geog, route_m, provisional)
			 VALUES ($1, $2, 'lodging', 'Pousada', '(12) 3974-0000', 'SRID=4326;POINT(-45.6622 -23.3854)', 87000, false)`,
			[]any{uuid.NewV4(), routeID}, sqlStateCheck,
		},
		// Os carimbos vão depender do ponto: apagar a rota não leva os pontos.
		{"apagar rota com pontos de carimbo", `DELETE FROM routes WHERE id = $1`, []any{routeID}, sqlStateForeignKey},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := pool.Exec(context.Background(), tc.sql, tc.args...)
			var pgErr *pgconn.PgError
			if !errors.As(err, &pgErr) {
				t.Fatalf("esperado erro %s do banco, veio %v", tc.state, err)
			}
			if pgErr.Code != tc.state {
				t.Errorf("código %s (%s), esperado %s", pgErr.Code, pgErr.Message, tc.state)
			}
		})
	}
}

func TestRouteSchemaDeletesStagesAndPoisWithRoute(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	routeID := insertTestRoute(t, pool)

	// Sem os pontos de carimbo, a rota pode sair, e leva etapas e apoios.
	if _, err := pool.Exec(ctx, "DELETE FROM stamp_points WHERE route_id = $1", routeID); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, "DELETE FROM routes WHERE id = $1", routeID); err != nil {
		t.Fatalf("apagar a rota: %v", err)
	}
	for _, table := range []string{"stages", "pois"} {
		var n int
		if err := pool.QueryRow(ctx, "SELECT count(*) FROM "+table).Scan(&n); err != nil {
			t.Fatal(err)
		}
		if n != 0 {
			t.Errorf("%s ficou com %d linhas depois de apagar a rota", table, n)
		}
	}
}

func TestRouteSchemaMeasuresInMeters(t *testing.T) {
	pool := testPool(t)
	routeID := insertTestRoute(t, pool)

	// geography mede no elipsoide, em metros: a linha de teste tem ~129,5 km
	// (Mogi → Paraibuna → Aparecida em linha reta) e o apoio fica ~100 m a
	// oeste da chegada.
	var lengthM, poiToStampM float64
	err := pool.QueryRow(context.Background(), `
		SELECT ST_Length(r.geog), ST_Distance(p.geog, s.geog)
		  FROM routes r
		  JOIN stamp_points s ON s.route_id = r.id
		  JOIN pois p ON p.route_id = r.id
		 WHERE r.id = $1`, routeID).Scan(&lengthM, &poiToStampM)
	if err != nil {
		t.Fatal(err)
	}
	if lengthM < 128_000 || lengthM > 131_000 {
		t.Errorf("comprimento da linha = %.0f m, esperado ~129,5 km", lengthM)
	}
	if poiToStampM < 90 || poiToStampM > 115 {
		t.Errorf("apoio a %.0f m da chegada, esperado ~100 m", poiToStampM)
	}
}
