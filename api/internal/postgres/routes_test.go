package postgres

import (
	"context"
	"errors"
	"math"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Testes do import-route (docs/rota/README.md, seção 9) com uma linha de
// teste: 12 km para leste, de Alfa a Gama passando por Beta, plana até Beta
// e com uma rampa de 100 m de subida de Beta a Gama.

const (
	testLat  = -23.0
	testLon0 = -46.0
	// testStepM é a distância entre os pontos da linha de teste.
	testStepM = 10.0
)

// metersPerDegreeLon é quantos metros tem um grau de longitude na latitude
// da linha de teste (aproximado: só para posicionar os pontos).
var metersPerDegreeLon = 111320 * math.Cos(testLat*math.Pi/180)

// lonAt é a longitude do ponto i da linha de teste.
func lonAt(i int) float64 {
	return testLon0 + float64(i)*testStepM/metersPerDegreeLon
}

// eastLine monta n pontos a cada 10 m para leste, com a altitude de z.
func eastLine(n int, z func(i int) float64) []route.Point {
	points := make([]route.Point, n)
	for i := range points {
		points[i] = route.Point{Lat: testLat, Lon: lonAt(i), Ele: z(i)}
	}
	return points
}

// flatThenRamp é plana em 500 m até o ponto 600 e sobe 100 m até o 1200.
func flatThenRamp(i int) float64 {
	if i <= 600 {
		return 500
	}
	return 500 + float64(i-600)/6
}

func ptr[T any](v T) *T { return &v }

// testManifest é a rota de teste: Alfa (largada), Beta e Gama (chegada).
func testManifest(provisional bool) route.Manifest {
	return route.Manifest{
		Slug:        "rota-teste",
		Name:        "Rota de teste",
		Provisional: ptr(provisional),
		GPXFile:     "teste.gpx",
		StampPoints: []route.StampPoint{
			{Slug: "alfa", Town: "Alfa", Name: "Centro de Alfa", Lat: testLat + 0.0005, Lon: lonAt(0)},
			{Slug: "beta", Town: "Beta", Name: "Centro de Beta", SealLabel: ptr("Be-\nta"), Lat: testLat, Lon: lonAt(600)},
			{Slug: "gama", Town: "Gama", Name: "Centro de Gama", Lat: testLat - 0.0005, Lon: lonAt(1200), IsFinal: true},
		},
		Stages: []route.StageInput{
			{Number: 1, StartTown: "Alfa", EndTown: "Beta", Note: ptr("Pouca sombra.")},
			{Number: 2, StartTown: "Beta", EndTown: "Gama"},
		},
	}
}

func testImport(provisional bool) route.Import {
	return route.Import{
		Manifest:     testManifest(provisional),
		Line:         eastLine(1201, flatThenRamp),
		SourceFile:   "teste.gpx",
		SourceSHA256: strings.Repeat("a1", 32),
	}
}

func mustImport(t *testing.T, pool *pgxpool.Pool, in route.Import) route.ImportResult {
	t.Helper()
	res, err := NewRoutes(pool).Import(context.Background(), in)
	if err != nil {
		t.Fatalf("importar: %v", err)
	}
	return res
}

// haversineM é a distância no globo (esfera) entre dois pontos, em metros.
func haversineM(a, b route.Point) float64 {
	const r = 6371008.8
	rad := math.Pi / 180
	dLat := (b.Lat - a.Lat) * rad
	dLon := (b.Lon - a.Lon) * rad
	h := math.Sin(dLat/2)*math.Sin(dLat/2) +
		math.Cos(a.Lat*rad)*math.Cos(b.Lat*rad)*math.Sin(dLon/2)*math.Sin(dLon/2)
	return 2 * r * math.Asin(math.Sqrt(h))
}

func TestImportRouteProvisional(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	in := testImport(true)
	res := mustImport(t, pool, in)

	if !res.Created || !res.Changed || res.Version != 1 {
		t.Errorf("Created=%v Changed=%v Version=%d, esperado rota nova na versão 1", res.Created, res.Changed, res.Version)
	}

	// length_m bate com a soma das distâncias entre os pontos (erro < 0,5%).
	var sum float64
	for i := 1; i < len(in.Line); i++ {
		sum += haversineM(in.Line[i-1], in.Line[i])
	}
	if diff := math.Abs(float64(res.LengthM)-sum) / sum; diff >= 0.005 {
		t.Errorf("length_m = %d, soma das distâncias = %.0f (erro %.2f%%)", res.LengthM, sum, diff*100)
	}

	var lengthM, offRoute, version int
	var provisional bool
	var sha string
	if err := pool.QueryRow(ctx, `
		SELECT length_m, off_route_m, provisional, version, source_sha256 FROM routes WHERE id = $1`, res.RouteID,
	).Scan(&lengthM, &offRoute, &provisional, &version, &sha); err != nil {
		t.Fatalf("ler a rota: %v", err)
	}
	if lengthM != res.LengthM || offRoute != route.OffRouteProvisionalM || !provisional || version != 1 || sha != in.SourceSHA256 {
		t.Errorf("rota gravada: length_m=%d off_route_m=%d provisional=%v version=%d sha=%s", lengthM, offRoute, provisional, version, sha)
	}

	// Etapas cobrem a linha inteira; a 1 é plana e a 2 sobe 100 m.
	stages, err := loadStagesForTest(pool, res.RouteID)
	if err != nil {
		t.Fatal(err)
	}
	if err := route.CheckStagesCover(stages, res.LengthM); err != nil {
		t.Errorf("etapas gravadas: %v", err)
	}
	if len(stages) != 2 {
		t.Fatalf("%d etapas, esperado 2", len(stages))
	}
	if s := stages[0]; s.AscentM != 0 || s.MinAltM != 500 || s.MaxAltM != 500 || s.Note == nil || *s.Note != "Pouca sombra." {
		t.Errorf("etapa 1: subida %d, altitudes %d–%d, nota %v; esperado 0, 500–500, com nota", s.AscentM, s.MinAltM, s.MaxAltM, s.Note)
	}
	if s := stages[1]; s.AscentM != 100 || s.MinAltM != 500 || s.MaxAltM != 600 || s.Note != nil {
		t.Errorf("etapa 2: subida %d, altitudes %d–%d; esperado 100, 500–600", s.AscentM, s.MinAltM, s.MaxAltM)
	}

	// Pontos de carimbo em ordem de route_m igual à do manifesto, provisórios
	// e com o raio folgado.
	rows, err := pool.Query(ctx, `
		SELECT slug, radius_m, provisional, is_final, seal_label FROM stamp_points
		WHERE route_id = $1 ORDER BY route_m`, res.RouteID)
	if err != nil {
		t.Fatal(err)
	}
	var slugs []string
	for rows.Next() {
		var slug string
		var radius int
		var prov, final bool
		var seal *string
		if err := rows.Scan(&slug, &radius, &prov, &final, &seal); err != nil {
			t.Fatal(err)
		}
		if radius != route.RadiusProvisionalM || !prov || final != (slug == "gama") {
			t.Errorf("%s: raio %d, provisional %v, is_final %v", slug, radius, prov, final)
		}
		if (slug == "beta") != (seal != nil) {
			t.Errorf("%s: seal_label %v", slug, seal)
		}
		slugs = append(slugs, slug)
	}
	rows.Close()
	if got := strings.Join(slugs, ","); got != "alfa,beta,gama" {
		t.Errorf("ordem dos pontos de carimbo = %s, esperado alfa,beta,gama", got)
	}

	// Apoios hipotéticos: 4 por cidade e 4 por etapa, provisórios, sem
	// telefone e perto da linha.
	want := 4*len(in.Manifest.StampPoints) + 4*len(in.Manifest.Stages)
	if res.HypotheticalPOIs != want || res.POIs != want {
		t.Errorf("HypotheticalPOIs=%d POIs=%d, esperado %d", res.HypotheticalPOIs, res.POIs, want)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM pois WHERE route_id = $1`, res.RouteID); n != want {
		t.Errorf("%d apoios no banco, esperado %d", n, want)
	}
	if n := countRows(t, pool, `
		SELECT count(*) FROM pois p JOIN routes r ON r.id = p.route_id
		WHERE p.route_id = $1 AND (NOT p.provisional OR p.phone IS NOT NULL OR ST_Distance(p.geog, r.geog) > 500)`,
		res.RouteID); n != 0 {
		t.Errorf("%d apoios hipotéticos não provisórios, com telefone ou a mais de 500 m da linha", n)
	}
	if n := countRows(t, pool, `
		SELECT count(*) FROM pois WHERE route_id = $1 AND kind = 'health'
		AND description = 'Local aproximado. Em emergência, ligue 192.'`, res.RouteID); n != len(in.Manifest.StampPoints) {
		t.Errorf("%d apoios de saúde mandando ligar para o 192, esperado um por cidade", n)
	}
	// O apoio do caminho fica no metro da fração da etapa.
	var waterM int
	if err := pool.QueryRow(ctx, `
		SELECT route_m FROM pois WHERE route_id = $1 AND name = 'Água no caminho' ORDER BY route_m LIMIT 1`,
		res.RouteID).Scan(&waterM); err != nil {
		t.Fatal(err)
	}
	if want := route.PathMeter(stages[0], 0.25); math.Abs(float64(waterM)-want) > 1 {
		t.Errorf("água da etapa 1 no metro %d, esperado %.0f", waterM, want)
	}
}

func loadStagesForTest(pool *pgxpool.Pool, routeID int16) ([]route.Stage, error) {
	tx, err := pool.Begin(context.Background())
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(context.Background())
	return loadStages(context.Background(), tx, routeID)
}

func TestImportRouteTwiceChangesNothing(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	first := mustImport(t, pool, testImport(true))

	var before string
	if err := pool.QueryRow(ctx, `SELECT updated_at::text FROM routes WHERE id = $1`, first.RouteID).Scan(&before); err != nil {
		t.Fatal(err)
	}
	second := mustImport(t, pool, testImport(true))
	if second.Created || second.Changed || second.Version != 1 || second.HypotheticalPOIs != 0 {
		t.Errorf("segunda importação: Created=%v Changed=%v Version=%d HypotheticalPOIs=%d; esperado nada mudar",
			second.Created, second.Changed, second.Version, second.HypotheticalPOIs)
	}
	var after string
	if err := pool.QueryRow(ctx, `SELECT updated_at::text FROM routes WHERE id = $1`, first.RouteID).Scan(&after); err != nil {
		t.Fatal(err)
	}
	if after != before {
		t.Errorf("updated_at mudou de %s para %s", before, after)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM pois`); n != first.POIs {
		t.Errorf("%d apoios depois da segunda importação, esperado %d", n, first.POIs)
	}
}

func TestImportRouteRejectsFarStampPoint(t *testing.T) {
	pool := testPool(t)
	in := testImport(true)
	in.Manifest.StampPoints[1].Lat += 0.01 // ~1,1 km ao norte da linha

	_, err := NewRoutes(pool).Import(context.Background(), in)
	var far *route.TooFarError
	if !errors.As(err, &far) {
		t.Fatalf("erro = %v, esperado *route.TooFarError", err)
	}
	if len(far.Places) != 1 || !strings.Contains(err.Error(), "beta") {
		t.Errorf("erro = %v, esperado só o ponto beta", err)
	}
	for _, table := range routeTables {
		if n := countRows(t, pool, `SELECT count(*) FROM `+table); n != 0 {
			t.Errorf("%s com %d linhas depois do erro, esperado nada gravado", table, n)
		}
	}
}

func TestImportRouteRejectsStampPointsOutOfOrder(t *testing.T) {
	pool := testPool(t)
	in := testImport(true)
	// Beta trocada de lugar com Gama: a etapa 2 terminaria antes de começar.
	in.Manifest.StampPoints[1].Lon, in.Manifest.StampPoints[2].Lon = lonAt(1150), lonAt(600)

	_, err := NewRoutes(pool).Import(context.Background(), in)
	if err == nil || !strings.Contains(err.Error(), "fora da ordem") {
		t.Fatalf("erro = %v, esperado pontos fora da ordem", err)
	}
}

func TestImportRouteNewFileBumpsVersion(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	first := mustImport(t, pool, testImport(true))

	// Arquivo novo: a linha começa 500 m antes, então tudo anda 500 m.
	in := testImport(true)
	in.Line = append(eastLine(1, func(int) float64 { return 500 }), in.Line...)
	in.Line[0].Lon = lonAt(-50)
	in.SourceSHA256 = strings.Repeat("b2", 32)
	second := mustImport(t, pool, in)

	if second.Created || !second.Changed || second.Version != 2 {
		t.Errorf("Created=%v Changed=%v Version=%d, esperado versão 2", second.Created, second.Changed, second.Version)
	}
	if second.HypotheticalPOIs != 0 {
		t.Errorf("%d apoios hipotéticos gerados de novo numa base com apoios", second.HypotheticalPOIs)
	}
	if d := second.LengthM - first.LengthM; d < 490 || d > 510 {
		t.Errorf("a linha cresceu %d m, esperado ~500", d)
	}

	// Pontos e apoios recalculados: o route_m bate com a linha nova.
	if n := countRows(t, pool, `
		SELECT count(*) FROM (
			SELECT p.route_m, round(ST_LineLocatePoint(r.geog, p.geog) * r.length_m)::int AS m
			FROM stamp_points p JOIN routes r ON r.id = p.route_id
			UNION ALL
			SELECT p.route_m, round(ST_LineLocatePoint(r.geog, p.geog) * r.length_m)::int
			FROM pois p JOIN routes r ON r.id = p.route_id
		) AS t WHERE route_m <> m`); n != 0 {
		t.Errorf("%d pontos ou apoios com route_m da linha velha", n)
	}
	var betaM int
	if err := pool.QueryRow(ctx, `SELECT route_m FROM stamp_points WHERE slug = 'beta'`).Scan(&betaM); err != nil {
		t.Fatal(err)
	}
	if betaM < 6490 || betaM > 6510 {
		t.Errorf("beta no metro %d, esperado ~6500", betaM)
	}
}

func TestImportRouteRejectsFarPOIOnNewLine(t *testing.T) {
	pool := testPool(t)
	first := mustImport(t, pool, testImport(true))

	// Linha nova que acaba em Beta: os apoios da etapa 2 ficam longe.
	in := testImport(true)
	in.Line = in.Line[:601]
	in.Manifest.StampPoints = in.Manifest.StampPoints[:2]
	in.Manifest.Stages = in.Manifest.Stages[:1]
	in.SourceSHA256 = strings.Repeat("c3", 32)
	_, err := NewRoutes(pool).Import(context.Background(), in)
	var far *route.TooFarError
	if !errors.As(err, &far) {
		t.Fatalf("erro = %v, esperado *route.TooFarError", err)
	}
	if !strings.Contains(err.Error(), "gama") || !strings.Contains(err.Error(), "Comida no caminho") {
		t.Errorf("erro = %v, esperado o ponto gama e os apoios da etapa 2", err)
	}
	if n := countRows(t, pool, `SELECT version FROM routes WHERE id = $1`, first.RouteID); n != 1 {
		t.Errorf("versão %d depois do erro, esperado 1", n)
	}
}

func TestImportRouteOfficialHasNoHypotheticalPOIs(t *testing.T) {
	pool := testPool(t)
	res := mustImport(t, pool, testImport(false))

	if res.HypotheticalPOIs != 0 || countRows(t, pool, `SELECT count(*) FROM pois`) != 0 {
		t.Errorf("rota oficial com apoios hipotéticos")
	}
	if n := countRows(t, pool, `SELECT off_route_m FROM routes WHERE id = $1`, res.RouteID); n != route.OffRouteOfficialM {
		t.Errorf("off_route_m = %d, esperado %d", n, route.OffRouteOfficialM)
	}
	if n := countRows(t, pool, `
		SELECT count(*) FROM stamp_points WHERE radius_m = $1 AND NOT provisional`, route.RadiusOfficialM); n != 3 {
		t.Errorf("%d pontos oficiais com raio de %d m, esperado 3", n, route.RadiusOfficialM)
	}
}

func TestImportRouteKeepsAltitudeOfKeptPoints(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	in := testImport(true)
	// Uma curva no ponto 300 (para o norte) e o morro de flatThenRamp.
	for i := 301; i < len(in.Line); i++ {
		in.Line[i].Lat += float64(i-300) * 0.00001
	}
	in.Manifest.StampPoints[1].Lat = in.Line[600].Lat
	in.Manifest.StampPoints[2].Lat = in.Line[1200].Lat
	res := mustImport(t, pool, in)

	if res.LinePoints >= len(in.Line)/10 {
		t.Errorf("a linha ficou com %d de %d pontos: a simplificação não tirou quase nada", res.LinePoints, len(in.Line))
	}
	rows, err := pool.Query(ctx, `
		SELECT ST_X(d.geom), ST_Y(d.geom), ST_Z(d.geom)
		FROM routes r, ST_DumpPoints(r.geog::geometry) AS d WHERE r.id = $1`, res.RouteID)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	byLon := make(map[float64]route.Point, len(in.Line))
	for _, p := range in.Line {
		byLon[p.Lon] = p
	}
	kept := 0
	for rows.Next() {
		var lon, lat, z float64
		if err := rows.Scan(&lon, &lat, &z); err != nil {
			t.Fatal(err)
		}
		orig, ok := byLon[lon]
		if !ok || orig.Lat != lat || orig.Ele != z {
			t.Errorf("ponto (%v, %v, %v) da linha não é um ponto do GPX com a mesma altitude", lon, lat, z)
		}
		kept++
	}
	for _, i := range []int{0, 300, 600, 1200} {
		if !containsLon(t, pool, res.RouteID, in.Line[i].Lon) {
			t.Errorf("o ponto %d (curva ou mudança de inclinação) saiu da linha", i)
		}
	}
	if kept != res.LinePoints {
		t.Errorf("%d pontos lidos, LinePoints = %d", kept, res.LinePoints)
	}
}

func containsLon(t *testing.T, pool *pgxpool.Pool, routeID int16, lon float64) bool {
	t.Helper()
	return countRows(t, pool, `
		SELECT count(*) FROM routes r, ST_DumpPoints(r.geog::geometry) AS d
		WHERE r.id = $1 AND ST_X(d.geom) = $2`, routeID, lon) == 1
}

func TestImportRouteElevationNoiseAddsNoAscent(t *testing.T) {
	pool := testPool(t)
	in := testImport(true)
	// ±5 m a cada 10 m: somando ponto a ponto, seriam ~3 km de subida. A
	// simplificação em 3D mantém esses pontos (5 m > 2 m), então quem tira o
	// ruído é a amostragem a cada 100 m.
	in.Line = eastLine(1201, func(i int) float64 {
		if i%2 == 0 {
			return 505
		}
		return 495
	})
	res := mustImport(t, pool, in)

	if res.LinePoints < 1000 {
		t.Fatalf("a linha ficou com %d pontos; o ruído precisa ficar na linha", res.LinePoints)
	}
	for _, s := range res.Stages {
		if s.AscentM > 10 {
			t.Errorf("etapa %d com %d m de subida só de ruído, esperado quase nada", s.Number, s.AscentM)
		}
	}
}

func TestImportRouteReplaceStampPoints(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	first := mustImport(t, pool, testImport(true))

	var oldID string
	if err := pool.QueryRow(ctx, `SELECT id::text FROM stamp_points WHERE slug = 'beta'`).Scan(&oldID); err != nil {
		t.Fatal(err)
	}

	in := testImport(true)
	in.Manifest.StampPoints[1].Name = "Igreja de Beta"
	in.ReplaceStampPoints = true
	second := mustImport(t, pool, in)
	if !second.Changed || second.Version != first.Version+1 {
		t.Errorf("Changed=%v Version=%d, esperado versão %d", second.Changed, second.Version, first.Version+1)
	}
	var newID, name string
	if err := pool.QueryRow(ctx, `SELECT id::text, name FROM stamp_points WHERE slug = 'beta'`).Scan(&newID, &name); err != nil {
		t.Fatal(err)
	}
	if newID == oldID || name != "Igreja de Beta" {
		t.Errorf("ponto beta: id %s (antes %s), nome %q; esperado trocado", newID, oldID, name)
	}

	// Com um carimbo usando o ponto (a tabela do F4.4 ainda não existe: uma
	// de teste faz o papel dela), a troca é recusada.
	if _, err := pool.Exec(ctx, `
		CREATE TABLE test_stamps (stamp_point_id uuid NOT NULL REFERENCES stamp_points (id));
		INSERT INTO test_stamps SELECT id FROM stamp_points WHERE slug = 'alfa'`); err != nil {
		t.Fatal(err)
	}
	if _, err := NewRoutes(pool).Import(ctx, in); !errors.Is(err, ErrStampPointsInUse) {
		t.Errorf("erro = %v, esperado ErrStampPointsInUse", err)
	}
}

func TestRoutesProvisional(t *testing.T) {
	pool := testPool(t)
	routes := NewRoutes(pool)
	ctx := context.Background()

	if s, err := routes.Provisional(ctx); err != nil || s != (ProvisionalSummary{}) {
		t.Errorf("base vazia: %+v, %v", s, err)
	}
	mustImport(t, pool, testImport(true))
	if s, err := routes.Provisional(ctx); err != nil || s != (ProvisionalSummary{Routes: 1, StampPoints: 3}) {
		t.Errorf("rota provisória: %+v, %v; esperado 1 rota e 3 pontos", s, err)
	}
}
