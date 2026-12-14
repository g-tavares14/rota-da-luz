package postgres

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Routes grava a rota, as etapas, os pontos de carimbo e os apoios
// (docs/rota/README.md). Os cálculos de distância e de metro na rota são
// feitos pelo PostGIS, na mesma transação da gravação.
type Routes struct {
	pool *pgxpool.Pool
}

// NewRoutes cria o repositório da rota sobre o pool.
func NewRoutes(pool *pgxpool.Pool) *Routes {
	return &Routes{pool: pool}
}

// metricSRID é a projeção em metros usada para simplificar a linha e amostrar
// as altitudes: SIRGAS 2000 / UTM 23S, que cobre a rota inteira.
const metricSRID = 31983

// sqlStateForeignKeyViolation é o erro do PostgreSQL quando um DELETE
// esbarra numa chave estrangeira sem cascata.
const sqlStateForeignKeyViolation = "23503"

// ErrStampPointsInUse é devolvido quando a troca dos pontos de carimbo pelo
// manifesto esbarra em carimbos que já usam os pontos (F4.4).
var ErrStampPointsInUse = errors.New("postgres: há carimbos usando os pontos de carimbo; corrija os pontos pelo painel")

// storedRoute é a linha de routes que já está no banco.
type storedRoute struct {
	id           int16
	name         string
	provisional  bool
	offRouteM    int
	sourceFile   string
	sourceSHA256 string
}

// place é um ponto de carimbo ou apoio a localizar na linha.
type place struct {
	id   string
	what string
	lon  float64
	lat  float64
	// Preenchidos por locate.
	routeM    int
	distanceM int
}

// Import grava a rota numa transação só (docs/rota/README.md, seções 4 e 5):
// simplifica a linha, localiza os pontos de carimbo e os apoios nela, calcula
// as etapas e, na rota provisória sem apoios, gera os apoios hipotéticos.
//
// Se algum ponto de carimbo ou apoio ficar a mais de 500 m da linha, nada é
// gravado e o erro é um *route.TooFarError com todos eles. A versão da rota
// soma 1 só quando algo muda: importar o mesmo arquivo de novo não muda nada.
func (r *Routes) Import(ctx context.Context, in route.Import) (route.ImportResult, error) {
	var res route.ImportResult
	err := pgx.BeginFunc(ctx, r.pool, func(tx pgx.Tx) error {
		var err error
		res, err = importRoute(ctx, tx, in)
		return err
	})
	if err != nil {
		var far *route.TooFarError
		if errors.As(err, &far) || errors.Is(err, ErrStampPointsInUse) {
			return route.ImportResult{}, err
		}
		return route.ImportResult{}, fmt.Errorf("postgres: importar a rota: %w", err)
	}
	return res, nil
}

// importPlan é o que vai ser gravado, já calculado e conferido.
type importPlan struct {
	stored storedRoute
	found  bool
	// fromManifest diz se os pontos de carimbo vêm do manifesto (primeira
	// carga ou troca) ou do banco.
	fromManifest bool
	points       []place
	pois         []place
	stages       []route.Stage
}

func importRoute(ctx context.Context, tx pgx.Tx, in route.Import) (route.ImportResult, error) {
	var res route.ImportResult
	if err := loadLine(ctx, tx, in.Line); err != nil {
		return res, err
	}
	if err := tx.QueryRow(ctx, `
		SELECT round(ST_Length(geog))::int, ST_NPoints(geog::geometry) FROM import_line`,
	).Scan(&res.LengthM, &res.LinePoints); err != nil {
		return res, fmt.Errorf("medir a linha: %w", err)
	}
	if res.LengthM <= 0 {
		return res, errors.New("a linha tem comprimento zero")
	}

	plan, err := planImport(ctx, tx, in, res.LengthM)
	if err != nil {
		return res, err
	}
	routeID, changed, err := writePlan(ctx, tx, in, plan, res.LengthM)
	if err != nil {
		return res, err
	}

	// Apoios hipotéticos: só na rota provisória e numa base sem apoios
	// (docs/rota/README.md, seção 2.3).
	if in.Manifest.IsProvisional() && len(plan.pois) == 0 {
		if res.HypotheticalPOIs, err = insertHypotheticalPOIs(ctx, tx, routeID, res.LengthM, plan.stages); err != nil {
			return res, err
		}
		changed = changed || res.HypotheticalPOIs > 0
	}

	if res.Version, err = bumpVersion(ctx, tx, routeID, changed && plan.found); err != nil {
		return res, err
	}
	res.RouteID = routeID
	res.Created = !plan.found
	res.Changed = changed || !plan.found
	res.Stages = plan.stages
	res.StampPoints = len(plan.points)
	res.POIs = len(plan.pois) + res.HypotheticalPOIs
	return res, nil
}

// planImport lê a rota que já está no banco, localiza os pontos de carimbo e
// os apoios na linha nova, confere distâncias e ordem e calcula as etapas.
// Não grava nada.
func planImport(ctx context.Context, tx pgx.Tx, in route.Import, lengthM int) (importPlan, error) {
	var plan importPlan
	var err error
	plan.stored, plan.found, err = lockRoute(ctx, tx, in.Manifest.Slug)
	if err != nil {
		return plan, err
	}

	// Pontos de carimbo: os do manifesto na primeira carga (ou com a opção de
	// troca); depois disso, os do banco, que só o painel muda.
	var towns map[string]int
	if plan.found {
		if plan.points, towns, err = storedStampPoints(ctx, tx, plan.stored.id); err != nil {
			return plan, err
		}
		if plan.pois, err = storedPOIs(ctx, tx, plan.stored.id); err != nil {
			return plan, err
		}
	}
	plan.fromManifest = len(plan.points) == 0 || in.ReplaceStampPoints
	if plan.fromManifest {
		plan.points, towns = manifestPlaces(in.Manifest)
	}

	if err := locate(ctx, tx, lengthM, plan.points); err != nil {
		return plan, err
	}
	if err := locate(ctx, tx, lengthM, plan.pois); err != nil {
		return plan, err
	}
	if err := checkNear(plan.points, plan.pois); err != nil {
		return plan, err
	}
	if plan.fromManifest {
		if err := checkManifestOrder(in.Manifest, plan.points); err != nil {
			return plan, err
		}
	}
	plan.stages, err = buildStages(ctx, tx, in.Manifest.Stages, plan.points, towns, lengthM)
	return plan, err
}

// writePlan grava a rota, as etapas, os pontos de carimbo e o route_m novo
// dos apoios, só onde algo mudou. Devolve o id da rota e se algo mudou.
func writePlan(ctx context.Context, tx pgx.Tx, in route.Import, plan importPlan, lengthM int) (int16, bool, error) {
	routeID := plan.stored.id
	changed := false
	var err error
	switch {
	case !plan.found:
		if routeID, err = insertRoute(ctx, tx, in, lengthM); err != nil {
			return 0, false, err
		}
	case routeChanged(plan.stored, in):
		if err := updateRoute(ctx, tx, routeID, in, lengthM); err != nil {
			return 0, false, err
		}
		changed = true
	}

	stagesChanged, err := saveStages(ctx, tx, routeID, plan.stages)
	if err != nil {
		return 0, false, err
	}

	var pointsChanged bool
	if plan.fromManifest {
		pointsChanged, err = replaceStampPoints(ctx, tx, routeID, in.Manifest, plan.points)
	} else {
		pointsChanged, err = updateRouteMeters(ctx, tx, "stamp_points", plan.points)
	}
	if err != nil {
		return 0, false, err
	}

	poisChanged, err := updateRouteMeters(ctx, tx, "pois", plan.pois)
	if err != nil {
		return 0, false, err
	}
	return routeID, changed || stagesChanged || pointsChanged || poisChanged, nil
}

// bumpVersion soma 1 na versão da rota quando algo mudou, junto com o
// updated_at (docs/rota/README.md, seção 5.2), e devolve a versão.
func bumpVersion(ctx context.Context, tx pgx.Tx, routeID int16, changed bool) (int, error) {
	var version int
	if !changed {
		if err := tx.QueryRow(ctx, `SELECT version FROM routes WHERE id = $1`, routeID).Scan(&version); err != nil {
			return 0, fmt.Errorf("ler a versão: %w", err)
		}
		return version, nil
	}
	err := tx.QueryRow(ctx, `
		UPDATE routes SET version = version + 1, updated_at = now()
		WHERE id = $1
		RETURNING version`, routeID).Scan(&version)
	if err != nil {
		return 0, fmt.Errorf("somar a versão: %w", err)
	}
	return version, nil
}

// loadLine projeta os pontos do GPX em metros (SIRGAS 2000 / UTM 23S),
// escolhe os que ficam com route.Simplify (2 m, contando a altitude) e grava
// a linha com as coordenadas originais desses pontos numa tabela temporária,
// que some no fim da transação.
func loadLine(ctx context.Context, tx pgx.Tx, line []route.Point) error {
	lons := make([]float64, len(line))
	lats := make([]float64, len(line))
	eles := make([]float64, len(line))
	for i, p := range line {
		lons[i], lats[i], eles[i] = p.Lon, p.Lat, p.Ele
	}

	var xs, ys []float64
	err := tx.QueryRow(ctx, `
		SELECT array_agg(ST_X(g) ORDER BY i), array_agg(ST_Y(g) ORDER BY i)
		FROM unnest($1::float8[], $2::float8[]) WITH ORDINALITY AS p (lon, lat, i),
		     LATERAL (SELECT ST_Transform(ST_SetSRID(ST_MakePoint(p.lon, p.lat), 4326), $3::int) AS g) AS t`,
		lons, lats, metricSRID,
	).Scan(&xs, &ys)
	if err != nil {
		return fmt.Errorf("projetar a linha: %w", err)
	}
	keep := route.Simplify(xs, ys, eles, route.SimplifyToleranceM)
	keptLons := make([]float64, len(keep))
	keptLats := make([]float64, len(keep))
	keptEles := make([]float64, len(keep))
	for i, k := range keep {
		keptLons[i], keptLats[i], keptEles[i] = lons[k], lats[k], eles[k]
	}

	if _, err := tx.Exec(ctx, `
		CREATE TEMP TABLE import_line (geog geography(LineStringZ, 4326) NOT NULL) ON COMMIT DROP`); err != nil {
		return fmt.Errorf("criar a linha temporária: %w", err)
	}
	_, err = tx.Exec(ctx, `
		INSERT INTO import_line (geog)
		SELECT ST_SetSRID(ST_MakeLine(ARRAY(
			SELECT ST_MakePoint(p.lon, p.lat, p.ele)
			FROM unnest($1::float8[], $2::float8[], $3::float8[]) WITH ORDINALITY AS p (lon, lat, ele, i)
			ORDER BY p.i
		)), 4326)::geography`, keptLons, keptLats, keptEles)
	if err != nil {
		return fmt.Errorf("gravar a linha temporária: %w", err)
	}
	return nil
}

// lockRoute lê a rota pelo slug com FOR UPDATE: dois import-route ao mesmo
// tempo esperam um pelo outro.
func lockRoute(ctx context.Context, tx pgx.Tx, slug string) (storedRoute, bool, error) {
	var s storedRoute
	err := tx.QueryRow(ctx, `
		SELECT id, name, provisional, off_route_m, source_file, source_sha256
		FROM routes WHERE slug = $1 FOR UPDATE`, slug,
	).Scan(&s.id, &s.name, &s.provisional, &s.offRouteM, &s.sourceFile, &s.sourceSHA256)
	if errors.Is(err, pgx.ErrNoRows) {
		return storedRoute{}, false, nil
	}
	if err != nil {
		return storedRoute{}, false, fmt.Errorf("ler a rota: %w", err)
	}
	return s, true, nil
}

// manifestPlaces devolve os pontos de carimbo do manifesto, com ids novos, e
// o índice de cada cidade.
func manifestPlaces(m route.Manifest) ([]place, map[string]int) {
	points := make([]place, len(m.StampPoints))
	towns := make(map[string]int, len(m.StampPoints))
	for i, p := range m.StampPoints {
		points[i] = place{id: uuid.NewV4().String(), what: "ponto de carimbo " + p.Slug, lon: p.Lon, lat: p.Lat}
		towns[p.Town] = i
	}
	return points, towns
}

// storedStampPoints lê os pontos de carimbo que já estão no banco e o índice
// de cada cidade. Uma cidade com dois pontos não pode ser ponta de etapa:
// fica de fora do índice e buildStages recusa.
func storedStampPoints(ctx context.Context, tx pgx.Tx, routeID int16) ([]place, map[string]int, error) {
	rows, err := tx.Query(ctx, `
		SELECT id::text, slug, town, ST_X(geog::geometry), ST_Y(geog::geometry)
		FROM stamp_points WHERE route_id = $1 ORDER BY route_m, slug`, routeID)
	if err != nil {
		return nil, nil, fmt.Errorf("ler os pontos de carimbo: %w", err)
	}
	defer rows.Close()
	var points []place
	towns := map[string]int{}
	for rows.Next() {
		var p place
		var slug, town string
		if err := rows.Scan(&p.id, &slug, &town, &p.lon, &p.lat); err != nil {
			return nil, nil, fmt.Errorf("ler ponto de carimbo: %w", err)
		}
		p.what = "ponto de carimbo " + slug
		if _, dup := towns[town]; dup {
			towns[town] = -1
		} else {
			towns[town] = len(points)
		}
		points = append(points, p)
	}
	if err := rows.Err(); err != nil {
		return nil, nil, fmt.Errorf("ler os pontos de carimbo: %w", err)
	}
	return points, towns, nil
}

// storedPOIs lê os apoios que já estão no banco.
func storedPOIs(ctx context.Context, tx pgx.Tx, routeID int16) ([]place, error) {
	rows, err := tx.Query(ctx, `
		SELECT id::text, name, ST_X(geog::geometry), ST_Y(geog::geometry)
		FROM pois WHERE route_id = $1 ORDER BY route_m, id`, routeID)
	if err != nil {
		return nil, fmt.Errorf("ler os apoios: %w", err)
	}
	defer rows.Close()
	var pois []place
	for rows.Next() {
		var p place
		var name string
		if err := rows.Scan(&p.id, &name, &p.lon, &p.lat); err != nil {
			return nil, fmt.Errorf("ler apoio: %w", err)
		}
		p.what = fmt.Sprintf("apoio %q (%s)", name, p.id)
		pois = append(pois, p)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("ler os apoios: %w", err)
	}
	return pois, nil
}

// locate calcula, para cada lugar, o metro da rota do ponto da linha mais
// perto (fração da linha × comprimento) e a distância até a linha, em metros.
func locate(ctx context.Context, tx pgx.Tx, lengthM int, places []place) error {
	if len(places) == 0 {
		return nil
	}
	lons := make([]float64, len(places))
	lats := make([]float64, len(places))
	for i, p := range places {
		lons[i], lats[i] = p.lon, p.lat
	}
	rows, err := tx.Query(ctx, `
		SELECT round(ST_LineLocatePoint(l.geog, pt.g) * $3)::int, round(ST_Distance(l.geog, pt.g))::int
		FROM import_line AS l,
		     unnest($1::float8[], $2::float8[]) WITH ORDINALITY AS u (lon, lat, i),
		     LATERAL (SELECT ST_SetSRID(ST_MakePoint(u.lon, u.lat), 4326)::geography AS g) AS pt
		ORDER BY u.i`, lons, lats, lengthM)
	if err != nil {
		return fmt.Errorf("localizar na linha: %w", err)
	}
	defer rows.Close()
	i := 0
	for rows.Next() {
		if err := rows.Scan(&places[i].routeM, &places[i].distanceM); err != nil {
			return fmt.Errorf("localizar na linha: %w", err)
		}
		i++
	}
	if err := rows.Err(); err != nil {
		return fmt.Errorf("localizar na linha: %w", err)
	}
	return nil
}

// checkNear junta num erro só todos os lugares a mais de 500 m da linha.
func checkNear(groups ...[]place) error {
	var far []route.FarPlace
	for _, places := range groups {
		for _, p := range places {
			if p.distanceM > route.MaxDistanceFromLineM {
				far = append(far, route.FarPlace{What: p.what, DistanceM: p.distanceM})
			}
		}
	}
	if len(far) > 0 {
		return &route.TooFarError{Places: far}
	}
	return nil
}

// checkManifestOrder confere que os pontos de carimbo do manifesto, que vêm
// na ordem da caminhada, ficam nessa ordem na linha. Numa linha que volta
// perto de si mesma, o ponto da linha mais perto pode ser o da passagem
// errada (docs/rota/README.md, seção 4.2).
func checkManifestOrder(m route.Manifest, points []place) error {
	for i := 1; i < len(points); i++ {
		if points[i].routeM < points[i-1].routeM {
			return fmt.Errorf("o ponto de carimbo %s (metro %d) vem antes de %s (metro %d) na linha; "+
				"os pontos de carimbo estão fora da ordem da linha",
				m.StampPoints[i].Slug, points[i].routeM, m.StampPoints[i-1].Slug, points[i-1].routeM)
		}
	}
	return nil
}

// buildStages calcula os metros de cada etapa pelos pontos de carimbo das
// cidades de saída e de chegada, com a primeira no 0 e a última no fim da
// linha, e as altitudes das amostras a cada 100 m.
func buildStages(ctx context.Context, tx pgx.Tx, inputs []route.StageInput, points []place, towns map[string]int, lengthM int) ([]route.Stage, error) {
	meterOf := func(stage int, town string) (int, error) {
		i, ok := towns[town]
		if !ok {
			return 0, fmt.Errorf("etapa %d: a cidade %q não tem ponto de carimbo no banco", stage, town)
		}
		if i < 0 {
			return 0, fmt.Errorf("etapa %d: a cidade %q tem mais de um ponto de carimbo", stage, town)
		}
		return points[i].routeM, nil
	}

	stages := make([]route.Stage, len(inputs))
	for i, in := range inputs {
		startM, err := meterOf(in.Number, in.StartTown)
		if err != nil {
			return nil, err
		}
		endM, err := meterOf(in.Number, in.EndTown)
		if err != nil {
			return nil, err
		}
		if endM <= startM {
			return nil, fmt.Errorf("etapa %d: %s (metro %d) vem depois de %s (metro %d) na linha; "+
				"os pontos de carimbo estão fora da ordem da linha", in.Number, in.StartTown, startM, in.EndTown, endM)
		}
		// A primeira começa no 0 e a última termina no fim da linha, mesmo
		// que os pontos das pontas fiquem alguns metros para dentro.
		if i == 0 {
			startM = 0
		}
		if i == len(inputs)-1 {
			endM = lengthM
		}
		stages[i] = route.Stage{Number: in.Number, StartTown: in.StartTown, EndTown: in.EndTown, StartM: startM, EndM: endM, Note: in.Note}
	}
	if err := route.CheckStagesCover(stages, lengthM); err != nil {
		return nil, err
	}

	for i := range stages {
		samples, err := elevationSamples(ctx, tx, stages[i], lengthM)
		if err != nil {
			return nil, err
		}
		stages[i].AscentM, stages[i].MinAltM, stages[i].MaxAltM = route.ElevationStats(samples)
	}
	return stages, nil
}

// elevationSamples devolve a altitude da linha da etapa a cada 100 m, do
// começo ao fim. A linha é cortada e amostrada na projeção em metros, que
// interpola o Z; a fração da etapa vem dos metros no elipsoide, e a diferença
// entre os dois comprimentos (menos de 0,1%) não muda as altitudes.
func elevationSamples(ctx context.Context, tx pgx.Tx, s route.Stage, lengthM int) ([]float64, error) {
	var start, end float64
	var middle []float64
	err := tx.QueryRow(ctx, `
		SELECT ST_Z(ST_StartPoint(sub.g)),
		       ARRAY(
		           SELECT ST_Z(d.geom)
		           FROM ST_DumpPoints(ST_LineInterpolatePoints(sub.g, LEAST(1.0, $3 / ST_Length(sub.g)), true)) AS d
		           ORDER BY d.path
		       ),
		       ST_Z(ST_EndPoint(sub.g))
		FROM import_line AS l,
		     LATERAL (SELECT ST_LineSubstring(ST_Transform(l.geog::geometry, $4::int), $1, $2) AS g) AS sub`,
		float64(s.StartM)/float64(lengthM), float64(s.EndM)/float64(lengthM),
		float64(route.ElevationSampleM), metricSRID,
	).Scan(&start, &middle, &end)
	if err != nil {
		return nil, fmt.Errorf("altitudes da etapa %d: %w", s.Number, err)
	}
	samples := make([]float64, 0, len(middle)+2)
	samples = append(samples, start)
	samples = append(samples, middle...)
	return append(samples, end), nil
}

// routeChanged diz se os dados da rota no manifesto ou o arquivo mudaram.
func routeChanged(s storedRoute, in route.Import) bool {
	m := in.Manifest
	return s.name != m.Name ||
		s.provisional != m.IsProvisional() ||
		s.offRouteM != m.OffRouteM() ||
		s.sourceFile != in.SourceFile ||
		s.sourceSHA256 != in.SourceSHA256
}

func insertRoute(ctx context.Context, tx pgx.Tx, in route.Import, lengthM int) (int16, error) {
	m := in.Manifest
	var id int16
	err := tx.QueryRow(ctx, `
		INSERT INTO routes (slug, name, geog, length_m, off_route_m, provisional, source_file, source_sha256)
		SELECT $1, $2, geog, $3, $4, $5, $6, $7 FROM import_line
		RETURNING id`,
		m.Slug, m.Name, lengthM, m.OffRouteM(), m.IsProvisional(), in.SourceFile, in.SourceSHA256,
	).Scan(&id)
	if err != nil {
		return 0, fmt.Errorf("gravar a rota: %w", err)
	}
	return id, nil
}

func updateRoute(ctx context.Context, tx pgx.Tx, id int16, in route.Import, lengthM int) error {
	m := in.Manifest
	_, err := tx.Exec(ctx, `
		UPDATE routes AS r
		SET name = $2, geog = l.geog, length_m = $3, off_route_m = $4, provisional = $5,
		    source_file = $6, source_sha256 = $7
		FROM import_line AS l
		WHERE r.id = $1`,
		id, m.Name, lengthM, m.OffRouteM(), m.IsProvisional(), in.SourceFile, in.SourceSHA256)
	if err != nil {
		return fmt.Errorf("atualizar a rota: %w", err)
	}
	return nil
}

// saveStages troca as etapas do banco pelas novas, se forem diferentes, e diz
// se trocou.
func saveStages(ctx context.Context, tx pgx.Tx, routeID int16, stages []route.Stage) (bool, error) {
	current, err := loadStages(ctx, tx, routeID)
	if err != nil {
		return false, err
	}
	if slices.EqualFunc(current, stages, equalStage) {
		return false, nil
	}
	if _, err := tx.Exec(ctx, `DELETE FROM stages WHERE route_id = $1`, routeID); err != nil {
		return false, fmt.Errorf("apagar as etapas: %w", err)
	}
	for _, s := range stages {
		_, err := tx.Exec(ctx, `
			INSERT INTO stages (route_id, number, start_town, end_town, start_m, end_m, ascent_m, min_alt_m, max_alt_m, note)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
			routeID, s.Number, s.StartTown, s.EndTown, s.StartM, s.EndM, s.AscentM, s.MinAltM, s.MaxAltM, s.Note)
		if err != nil {
			return false, fmt.Errorf("gravar a etapa %d: %w", s.Number, err)
		}
	}
	return true, closeChangedNotices(ctx, tx, routeID)
}

// loadStages lê as etapas da rota em ordem.
func loadStages(ctx context.Context, tx pgx.Tx, routeID int16) ([]route.Stage, error) {
	rows, err := tx.Query(ctx, `
		SELECT number, start_town, end_town, start_m, end_m, ascent_m, min_alt_m, max_alt_m, note
		FROM stages WHERE route_id = $1 ORDER BY number`, routeID)
	if err != nil {
		return nil, fmt.Errorf("ler as etapas: %w", err)
	}
	defer rows.Close()
	var stages []route.Stage
	for rows.Next() {
		var s route.Stage
		if err := rows.Scan(&s.Number, &s.StartTown, &s.EndTown, &s.StartM, &s.EndM, &s.AscentM, &s.MinAltM, &s.MaxAltM, &s.Note); err != nil {
			return nil, fmt.Errorf("ler etapa: %w", err)
		}
		stages = append(stages, s)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("ler as etapas: %w", err)
	}
	return stages, nil
}

func equalStage(a, b route.Stage) bool {
	sameNote := (a.Note == nil && b.Note == nil) || (a.Note != nil && b.Note != nil && *a.Note == *b.Note)
	a.Note, b.Note = nil, nil
	return sameNote && a == b
}

// replaceStampPoints apaga os pontos de carimbo da rota e grava os do
// manifesto. Se algum carimbo já usa um ponto, a chave estrangeira sem
// cascata (F4.4) barra o DELETE e nada muda.
func replaceStampPoints(ctx context.Context, tx pgx.Tx, routeID int16, m route.Manifest, points []place) (bool, error) {
	tag, err := tx.Exec(ctx, `DELETE FROM stamp_points WHERE route_id = $1`, routeID)
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == sqlStateForeignKeyViolation {
			return false, ErrStampPointsInUse
		}
		return false, fmt.Errorf("apagar os pontos de carimbo: %w", err)
	}
	for i, p := range m.StampPoints {
		_, err := tx.Exec(ctx, `
			INSERT INTO stamp_points (id, route_id, slug, town, name, seal_label, geog, radius_m, route_m, is_final, provisional)
			VALUES ($1::uuid, $2, $3, $4, $5, $6, ST_SetSRID(ST_MakePoint($7, $8), 4326)::geography, $9, $10, $11, $12)`,
			points[i].id, routeID, p.Slug, p.Town, p.Name, p.SealLabel, p.Lon, p.Lat,
			m.RadiusM(), points[i].routeM, p.IsFinal, m.IsProvisional())
		if err != nil {
			return false, fmt.Errorf("gravar o ponto de carimbo %s: %w", p.Slug, err)
		}
	}
	return tag.RowsAffected() > 0 || len(points) > 0, nil
}

// updateRouteMeters grava o route_m novo dos pontos de carimbo ou dos apoios
// que mudaram e diz se algum mudou.
func updateRouteMeters(ctx context.Context, tx pgx.Tx, table string, places []place) (bool, error) {
	if len(places) == 0 {
		return false, nil
	}
	ids := make([]string, len(places))
	meters := make([]int, len(places))
	for i, p := range places {
		ids[i], meters[i] = p.id, p.routeM
	}
	// table vem de uma lista fixa no código, nunca de quem chama de fora.
	var query string
	switch table {
	case "stamp_points":
		query = `
			UPDATE stamp_points AS t SET route_m = u.m, updated_at = now()
			FROM unnest($1::uuid[], $2::int[]) AS u (id, m)
			WHERE t.id = u.id AND t.route_m <> u.m`
	case "pois":
		query = `
			UPDATE pois AS t SET route_m = u.m, updated_at = now()
			FROM unnest($1::uuid[], $2::int[]) AS u (id, m)
			WHERE t.id = u.id AND t.route_m <> u.m`
	default:
		return false, fmt.Errorf("tabela %q não tem route_m", table)
	}
	tag, err := tx.Exec(ctx, query, ids, meters)
	if err != nil {
		return false, fmt.Errorf("recalcular o route_m de %s: %w", table, err)
	}
	return tag.RowsAffected() > 0, nil
}

// insertHypotheticalPOIs gera os apoios hipotéticos da rota provisória: 4 em
// volta de cada ponto de carimbo e 4 em cima da linha em cada etapa, todos
// provisórios e sem telefone. Devolve quantos gravou.
func insertHypotheticalPOIs(ctx context.Context, tx pgx.Tx, routeID int16, lengthM int, stages []route.Stage) (int, error) {
	city, err := cityPOIPlaces(ctx, tx, routeID)
	if err != nil {
		return 0, err
	}
	if err := locate(ctx, tx, lengthM, city.places); err != nil {
		return 0, err
	}
	if err := checkNear(city.places); err != nil {
		return 0, err
	}
	path, err := pathPOIPlaces(ctx, tx, lengthM, stages)
	if err != nil {
		return 0, err
	}
	// O route_m sai do mesmo cálculo dos outros lugares, para um import-route
	// seguinte com a mesma linha não achar diferença de 1 m.
	if err := locate(ctx, tx, lengthM, path.places); err != nil {
		return 0, err
	}

	all := slices.Concat(city.places, path.places)
	kinds := slices.Concat(city.kinds, path.kinds)
	for i, p := range all {
		_, err := tx.Exec(ctx, `
			INSERT INTO pois (id, route_id, kind, name, description, geog, route_m, provisional)
			VALUES ($1::uuid, $2, $3, $4, $5, ST_SetSRID(ST_MakePoint($6, $7), 4326)::geography, $8, true)`,
			p.id, routeID, kinds[i].Kind, kinds[i].Name, kinds[i].Description, p.lon, p.lat, p.routeM)
		if err != nil {
			return 0, fmt.Errorf("gravar o apoio hipotético %q: %w", kinds[i].Name, err)
		}
	}
	return len(all), nil
}

// hypotheticalPlaces são os lugares dos apoios hipotéticos e o que é cada um,
// na mesma ordem.
type hypotheticalPlaces struct {
	places []place
	kinds  []route.HypotheticalPOI
}

func (h *hypotheticalPlaces) add(p place, k route.HypotheticalPOI) {
	p.id = uuid.NewV4().String()
	h.places = append(h.places, p)
	h.kinds = append(h.kinds, k)
}

// cityPOIPlaces põe os apoios das cidades em volta dos pontos de carimbo já
// gravados.
func cityPOIPlaces(ctx context.Context, tx pgx.Tx, routeID int16) (hypotheticalPlaces, error) {
	points, _, err := storedStampPoints(ctx, tx, routeID)
	if err != nil {
		return hypotheticalPlaces{}, err
	}
	var h hypotheticalPlaces
	for _, p := range points {
		for _, c := range route.CityPOIs {
			h.add(place{
				what: fmt.Sprintf("apoio hipotético %q perto do %s", c.Name, p.what),
				lon:  p.lon + c.DLon,
				lat:  p.lat + c.DLat,
			}, c.HypotheticalPOI)
		}
	}
	return h, nil
}

// pathPOIPlaces põe os apoios do caminho em cima da linha, nas frações de
// cada etapa.
func pathPOIPlaces(ctx context.Context, tx pgx.Tx, lengthM int, stages []route.Stage) (hypotheticalPlaces, error) {
	var h hypotheticalPlaces
	for _, s := range stages {
		for _, pp := range route.PathPOIs {
			meter := route.PathMeter(s, pp.Fraction)
			var p place
			err := tx.QueryRow(ctx, `
				SELECT ST_X(pt), ST_Y(pt)
				FROM import_line AS l,
				     LATERAL (SELECT ST_Force2D(ST_LineInterpolatePoint(l.geog, $1)::geometry) AS pt) AS i`,
				meter/float64(lengthM),
			).Scan(&p.lon, &p.lat)
			if err != nil {
				return hypotheticalPlaces{}, fmt.Errorf("apoio %q da etapa %d: %w", pp.Name, s.Number, err)
			}
			h.add(p, pp.HypotheticalPOI)
		}
	}
	return h, nil
}

// ProvisionalSummary conta o que ainda é provisório no banco: rotas e pontos
// de carimbo (decisão 0027).
type ProvisionalSummary struct {
	Routes      int
	StampPoints int
}

// Provisional conta as rotas e os pontos de carimbo com provisional = true.
func (r *Routes) Provisional(ctx context.Context) (ProvisionalSummary, error) {
	var s ProvisionalSummary
	err := r.pool.QueryRow(ctx, `
		SELECT (SELECT count(*) FROM routes WHERE provisional),
		       (SELECT count(*) FROM stamp_points WHERE provisional)`,
	).Scan(&s.Routes, &s.StampPoints)
	if err != nil {
		return ProvisionalSummary{}, fmt.Errorf("postgres: contar dados provisórios: %w", err)
	}
	return s, nil
}
