package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"fmt"
	"io"
	"log/slog"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"
)

// testSchemaURL cria um schema só para o teste e devolve a URL do banco de
// teste apontando para ele, para o comando migrar e gravar ali.
func testSchemaURL(t *testing.T) string {
	t.Helper()
	dbURL := os.Getenv("TEST_DATABASE_URL")
	if dbURL == "" {
		t.Skip("TEST_DATABASE_URL não definida")
	}
	ctx := context.Background()
	schema := "test_import_" + strings.ToLower(rand.Text())

	admin, err := pgx.Connect(ctx, dbURL)
	if err != nil {
		t.Fatalf("conectar: %v", err)
	}
	defer admin.Close(ctx)
	if _, err := admin.Exec(ctx, "CREATE SCHEMA "+schema); err != nil {
		t.Fatalf("criar schema: %v", err)
	}
	t.Cleanup(func() {
		conn, err := pgx.Connect(context.Background(), dbURL)
		if err != nil {
			t.Errorf("conectar para limpar: %v", err)
			return
		}
		defer conn.Close(context.Background())
		if _, err := conn.Exec(context.Background(), "DROP SCHEMA "+schema+" CASCADE"); err != nil {
			t.Errorf("apagar schema: %v", err)
		}
	})

	u, err := url.Parse(dbURL)
	if err != nil {
		t.Fatalf("TEST_DATABASE_URL: %v", err)
	}
	q := u.Query()
	// O public fica depois do schema do teste: é onde estão os tipos e as
	// funções do PostGIS (geography, ST_*).
	q.Set("search_path", schema+",public")
	u.RawQuery = q.Encode()
	return u.String()
}

func envWith(databaseURL string) func(string) string {
	return func(key string) string {
		if key == "DATABASE_URL" {
			return databaseURL
		}
		return ""
	}
}

// writeTestRoute grava num diretório temporário um GPX de 2 km para leste,
// com um ponto a cada 10 m, e o manifesto com 2 cidades e 1 etapa. Devolve
// o caminho do manifesto.
func writeTestRoute(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	var gpx strings.Builder
	gpx.WriteString(`<?xml version="1.0"?><gpx version="1.1"><trk><trkseg>`)
	for i := 0; i <= 200; i++ {
		fmt.Fprintf(&gpx, `<trkpt lat="-23.0" lon="%.7f"><ele>%d</ele></trkpt>`, -46.0+float64(i)*0.0000976, 600+i/10)
	}
	gpx.WriteString(`</trkseg></trk></gpx>`)
	if err := os.WriteFile(filepath.Join(dir, "teste.gpx"), []byte(gpx.String()), 0o600); err != nil {
		t.Fatal(err)
	}
	manifest := `{
		"slug": "rota-teste", "name": "Rota de teste", "provisional": true, "gpx_file": "teste.gpx",
		"stamp_points": [
			{"slug": "alfa", "town": "Alfa", "name": "Centro de Alfa", "lat": -23.0, "lon": -46.0},
			{"slug": "beta", "town": "Beta", "name": "Centro de Beta", "lat": -23.0, "lon": -45.9805, "is_final": true}
		],
		"stages": [{"number": 1, "start_town": "Alfa", "end_town": "Beta"}]
	}`
	path := filepath.Join(dir, "rota.json")
	if err := os.WriteFile(path, []byte(manifest), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestRunImportsAndIsIdempotent(t *testing.T) {
	dbURL := testSchemaURL(t)
	manifest := writeTestRoute(t)
	ctx := context.Background()

	var out bytes.Buffer
	log := slog.New(slog.NewTextHandler(&out, nil))
	if err := run(ctx, []string{"-manifest", manifest}, envWith(dbURL), log); err != nil {
		t.Fatalf("primeira importação: %v", err)
	}
	for _, want := range []string{"rota criada", "version=1", "hypothetical_pois=12", "etapa", "rota provisória"} {
		if !strings.Contains(out.String(), want) {
			t.Errorf("log sem %q:\n%s", want, out.String())
		}
	}

	out.Reset()
	if err := run(ctx, []string{"-manifest", manifest}, envWith(dbURL), log); err != nil {
		t.Fatalf("segunda importação: %v", err)
	}
	if !strings.Contains(out.String(), "nada mudou") || !strings.Contains(out.String(), "version=1") {
		t.Errorf("segunda importação devia não mudar nada:\n%s", out.String())
	}

	out.Reset()
	if err := run(ctx, []string{"-manifest", manifest, "-replace-stamp-points"}, envWith(dbURL), log); err != nil {
		t.Fatalf("troca dos pontos: %v", err)
	}
	if !strings.Contains(out.String(), "rota atualizada") || !strings.Contains(out.String(), "version=2") {
		t.Errorf("a troca dos pontos devia somar 1 na versão:\n%s", out.String())
	}
}

func TestRunRejectsBadInput(t *testing.T) {
	manifest := writeTestRoute(t)
	dir := filepath.Dir(manifest)
	if err := os.WriteFile(filepath.Join(dir, "sem-gpx.json"),
		[]byte(strings.Replace(mustRead(t, manifest), "teste.gpx", "nao-existe.gpx", 1)), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "ruim.gpx"), []byte("<gpx>"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "gpx-ruim.json"),
		[]byte(strings.Replace(mustRead(t, manifest), "teste.gpx", "ruim.gpx", 1)), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "invalido.json"), []byte(`{"slug": "x"}`), 0o600); err != nil {
		t.Fatal(err)
	}

	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	cases := map[string]struct {
		args []string
		env  func(string) string
		want string
	}{
		"opção desconhecida": {[]string{"-xyz"}, envWith("postgres://x"), "argumentos"},
		"sem manifesto":      {nil, envWith("postgres://x"), "-manifest"},
		"sem DATABASE_URL":   {[]string{"-manifest", manifest}, envWith(""), "DATABASE_URL"},
		"manifesto sumido":   {[]string{"-manifest", filepath.Join(dir, "nada.json")}, envWith("postgres://x"), "abrir o manifesto"},
		"manifesto inválido": {[]string{"-manifest", filepath.Join(dir, "invalido.json")}, envWith("postgres://x"), "manifesto"},
		"GPX sumido":         {[]string{"-manifest", filepath.Join(dir, "sem-gpx.json")}, envWith("postgres://x"), "abrir o GPX"},
		"GPX inválido":       {[]string{"-manifest", filepath.Join(dir, "gpx-ruim.json")}, envWith("postgres://x"), "gpx"},
		"banco inválido":     {[]string{"-manifest", manifest}, envWith("://banco"), "postgres"},
	}
	for name, c := range cases {
		t.Run(name, func(t *testing.T) {
			err := run(context.Background(), c.args, c.env, log)
			if err == nil || !strings.Contains(err.Error(), c.want) {
				t.Errorf("erro = %v, esperado com %q", err, c.want)
			}
		})
	}
}

func mustRead(t *testing.T, path string) string {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(data)
}

// TestRunImportsProvisionalRoute importa a rota provisória do repositório
// (data/rota-provisoria) numa base vazia e confere o que a especificação pede
// (docs/rota/README.md, seções 2 e 9).
func TestRunImportsProvisionalRoute(t *testing.T) {
	dbURL := testSchemaURL(t)
	ctx := context.Background()
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	if err := run(ctx, []string{"-manifest", "../../data/rota-provisoria/rota.json"}, envWith(dbURL), log); err != nil {
		t.Fatalf("importar a rota provisória: %v", err)
	}

	db, err := pgx.Connect(ctx, dbURL)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close(ctx)

	var lengthM, offRoute int
	var provisional bool
	if err := db.QueryRow(ctx, `SELECT length_m, off_route_m, provisional FROM routes WHERE slug = 'rota-da-luz'`).
		Scan(&lengthM, &offRoute, &provisional); err != nil {
		t.Fatal(err)
	}
	// A pé são ~200 km; muito abaixo, o roteador cortou caminho.
	if lengthM < 180_000 || lengthM > 220_000 || offRoute != 300 || !provisional {
		t.Errorf("rota: length_m=%d off_route_m=%d provisional=%v", lengthM, offRoute, provisional)
	}

	rows, err := db.Query(ctx, `SELECT slug FROM stamp_points WHERE provisional AND radius_m = 300 ORDER BY route_m`)
	if err != nil {
		t.Fatal(err)
	}
	slugs, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		t.Fatal(err)
	}
	want := "mogi-das-cruzes,guararema,santa-branca,paraibuna,redencao-da-serra,taubate,pindamonhangaba,roseira,aparecida"
	if got := strings.Join(slugs, ","); got != want {
		t.Errorf("pontos de carimbo em ordem de route_m:\n%s\nesperado:\n%s", got, want)
	}

	var stages, pois, badPOIs int
	if err := db.QueryRow(ctx, `SELECT count(*) FROM stages`).Scan(&stages); err != nil {
		t.Fatal(err)
	}
	if err := db.QueryRow(ctx, `
		SELECT count(*), count(*) FILTER (WHERE NOT p.provisional OR p.phone IS NOT NULL OR ST_Distance(p.geog, r.geog) > 500)
		FROM pois p JOIN routes r ON r.id = p.route_id`).Scan(&pois, &badPOIs); err != nil {
		t.Fatal(err)
	}
	if stages != 7 || pois != 64 || badPOIs != 0 {
		t.Errorf("%d etapas e %d apoios (%d não provisórios, com telefone ou longe da linha); esperado 7 e 64", stages, pois, badPOIs)
	}
}
