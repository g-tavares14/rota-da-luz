package postgres

import (
	"bytes"
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/emergency"
	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Testes do pacote offline no banco (docs/pacote-offline/README.md, seção 8).

func TestRoutesPackage(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	in := testImport(true)
	res := mustImport(t, pool, in)
	routes := NewRoutes(pool)

	version, err := routes.PackageVersion(ctx, "rota-teste")
	if err != nil || version != 1 {
		t.Fatalf("PackageVersion = %d, %v; quer 1", version, err)
	}

	pkg, err := routes.Package(ctx, "rota-teste")
	if err != nil {
		t.Fatal(err)
	}
	r := pkg.Route
	if r.Slug != "rota-teste" || r.Name != "Rota de teste" || r.Version != 1 || !r.Provisional ||
		r.LengthM != res.LengthM || r.OffRouteM != route.OffRouteProvisionalM {
		t.Errorf("rota do pacote: %+v", r)
	}
	if len(r.Points) != res.LinePoints {
		t.Errorf("%d pontos na linha do pacote, %d no banco", len(r.Points), res.LinePoints)
	}
	// A linha sai na ordem, com a altitude: começa plana em Alfa e termina
	// 100 m acima, em Gama.
	first, last := r.Points[0], r.Points[len(r.Points)-1]
	if first.Lon >= last.Lon || first.Ele != 500 || last.Ele != 600 {
		t.Errorf("linha fora de ordem ou sem altitude: primeiro %+v, último %+v", first, last)
	}

	if len(pkg.Stages) != 2 || pkg.Stages[0].Number != 1 || pkg.Stages[1].AscentM != 100 ||
		pkg.Stages[0].Note == nil || pkg.Stages[1].Note != nil {
		t.Errorf("etapas do pacote: %+v", pkg.Stages)
	}

	var slugs []string
	for _, p := range pkg.StampPoints {
		slugs = append(slugs, p.Slug)
		if !p.Provisional || p.RadiusM != route.RadiusProvisionalM || p.IsFinal != (p.Slug == "gama") ||
			(p.SealLabel != nil) != (p.Slug == "beta") || p.ID == "" {
			t.Errorf("ponto de carimbo do pacote: %+v", p)
		}
	}
	if got := strings.Join(slugs, ","); got != "alfa,beta,gama" {
		t.Errorf("pontos de carimbo em ordem %s, quer alfa,beta,gama", got)
	}
	if beta := pkg.StampPoints[1]; beta.Lat != testLat || beta.Lon != lonAt(600) {
		t.Errorf("coordenadas de beta: %v, %v", beta.Lat, beta.Lon)
	}

	if len(pkg.POIs) != res.POIs {
		t.Fatalf("%d apoios no pacote, %d no banco", len(pkg.POIs), res.POIs)
	}
	for i, p := range pkg.POIs {
		if i > 0 && p.RouteM < pkg.POIs[i-1].RouteM {
			t.Errorf("apoio %d fora da ordem de route_m", i)
		}
		if !p.Provisional || p.Phone != nil || p.Description == nil || p.Kind == "" {
			t.Errorf("apoio do pacote: %+v", p)
		}
	}
}

func TestRoutesPackageVersionFollowsImport(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	mustImport(t, pool, testImport(true))

	in := testImport(true)
	in.SourceSHA256 = strings.Repeat("b2", 32)
	mustImport(t, pool, in)

	routes := NewRoutes(pool)
	version, err := routes.PackageVersion(ctx, "rota-teste")
	if err != nil || version != 2 {
		t.Errorf("PackageVersion depois do arquivo novo = %d, %v; quer 2", version, err)
	}
	pkg, err := routes.Package(ctx, "rota-teste")
	if err != nil || pkg.Route.Version != 2 {
		t.Errorf("Package depois do arquivo novo: versão %d, %v; quer 2", pkg.Route.Version, err)
	}
}

func TestRoutesPackageNotFound(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	routes := NewRoutes(pool)
	if _, err := routes.PackageVersion(ctx, "nao-existe"); !errors.Is(err, route.ErrRouteNotFound) {
		t.Errorf("PackageVersion sem rota: %v", err)
	}
	if _, err := routes.Package(ctx, "nao-existe"); !errors.Is(err, route.ErrRouteNotFound) {
		t.Errorf("Package sem rota: %v", err)
	}
}

func TestRoutesPackageDatabaseError(t *testing.T) {
	pool := testPool(t)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	routes := NewRoutes(pool)
	if _, err := routes.PackageVersion(ctx, "rota-teste"); err == nil || errors.Is(err, route.ErrRouteNotFound) {
		t.Errorf("PackageVersion com o contexto cancelado: %v", err)
	}
	if _, err := routes.Package(ctx, "rota-teste"); err == nil || errors.Is(err, route.ErrRouteNotFound) {
		t.Errorf("Package com o contexto cancelado: %v", err)
	}
}

// TestPackageProvisionalRoute monta o pacote da rota provisória de verdade
// (data/rota-provisoria) e registra o tamanho dele (seção 6 da
// especificação do pacote).
func TestPackageProvisionalRoute(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()
	in := readProvisionalImport(t)
	mustImport(t, pool, in)

	pkg, err := NewRoutes(pool).Package(ctx, route.MainSlug)
	if err != nil {
		t.Fatal(err)
	}
	if len(pkg.Stages) != 7 || len(pkg.StampPoints) != 9 || len(pkg.POIs) != 64 || !pkg.Route.Provisional {
		t.Errorf("rota provisória: %d etapas, %d pontos de carimbo, %d apoios, provisional %v",
			len(pkg.Stages), len(pkg.StampPoints), len(pkg.POIs), pkg.Route.Provisional)
	}
	for i, p := range pkg.StampPoints {
		if p.Slug != in.Manifest.StampPoints[i].Slug || !p.Provisional {
			t.Errorf("ponto de carimbo %d: %s (provisional %v), quer %s", i, p.Slug, p.Provisional, in.Manifest.StampPoints[i].Slug)
		}
	}
	for _, p := range pkg.POIs {
		if !p.Provisional {
			t.Errorf("apoio %s não é provisório", p.ID)
		}
	}

	content, err := emergency.Load()
	if err != nil {
		t.Fatal(err)
	}
	pkg.EmergencyNumbers, pkg.FirstAid = content.Numbers, content.FirstAid
	built, err := route.BuildPackage(pkg)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Contains(built.JSON, []byte(`"provisional":true`)) {
		t.Error("pacote da rota provisória sem a marca provisional")
	}
	t.Logf("pacote da rota provisória: %d pontos na linha, linha %d bytes, %d bytes de JSON, %d bytes com gzip",
		len(pkg.Route.Points), len(route.EncodePolyline6(pkg.Route.Points)), len(built.JSON), len(built.Gzip))
}

// readProvisionalImport lê o manifesto e o GPX da rota provisória como o
// import-route faz.
func readProvisionalImport(t *testing.T) route.Import {
	t.Helper()
	dir := filepath.Join("..", "..", "data", "rota-provisoria")
	f, err := os.Open(filepath.Join(dir, "rota.json"))
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	m, err := route.ParseManifest(f)
	if err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(filepath.Join(dir, m.GPXFile))
	if err != nil {
		t.Fatal(err)
	}
	line, err := route.ParseGPX(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	return route.Import{Manifest: m, Line: line, SourceFile: m.GPXFile, SourceSHA256: strings.Repeat("c3", 32)}
}
