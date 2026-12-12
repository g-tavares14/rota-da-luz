package route

import (
	"bytes"
	"compress/gzip"
	"encoding/json"
	"io"
	"regexp"
	"strings"
	"testing"
)

var etagPattern = regexp.MustCompile(`^W/"[a-z0-9-]+-v[0-9]+-[0-9a-f]{12}"$`)

func samplePackage() Package {
	note := "Pouca sombra do km 18 ao 24."
	return Package{
		Route: PackageRoute{
			Slug: "rota-da-luz", Name: "Rota da Luz", Version: 12, Provisional: true,
			LengthM: 1000, OffRouteM: 300,
			Points: []Point{
				{Lat: -23.5229, Lon: -46.1881, Ele: 742.4},
				{Lat: -23.5200, Lon: -46.1850, Ele: 745.6},
				{Lat: -23.5150, Lon: -46.1800, Ele: 751.5},
			},
		},
		Stages: []PackageStage{{Number: 1, StartTown: "Mogi das Cruzes", EndTown: "Guararema", StartM: 0, EndM: 1000, Note: &note}},
		StampPoints: []PackageStampPoint{{
			ID: "8f14e45f-0000-4000-8000-000000000000", Slug: "mogi-das-cruzes", Town: "Mogi das Cruzes",
			Name: "Centro de Mogi das Cruzes", Lat: -23.52290049, Lon: -46.18809951, RadiusM: 300, Provisional: true,
		}},
		POIs: []PackagePOI{{
			ID: "c9f0f895-0000-4000-8000-000000000000", Kind: KindWater, Name: "Água no centro",
			Lat: -23.5219, Lon: -46.1881, RouteM: 100, Provisional: true,
		}},
	}
}

func TestBuildPackage(t *testing.T) {
	in := samplePackage()
	built, err := BuildPackage(in)
	if err != nil {
		t.Fatal(err)
	}
	if built.Version != 12 || !etagPattern.MatchString(built.ETag) || !strings.HasPrefix(built.ETag, `W/"rota-da-luz-v12-`) {
		t.Errorf("versão %d, ETag %s", built.Version, built.ETag)
	}
	again, err := BuildPackage(in)
	if err != nil {
		t.Fatal(err)
	}
	if again.ETag != built.ETag || !bytes.Equal(again.JSON, built.JSON) {
		t.Error("o mesmo pacote montado duas vezes saiu diferente")
	}

	var got map[string]any
	if err := json.Unmarshal(built.JSON, &got); err != nil {
		t.Fatal(err)
	}
	if got["format"] != float64(PackageFormat) {
		t.Errorf("format = %v", got["format"])
	}
	route := got["route"].(map[string]any)
	if _, ok := route["Points"]; ok {
		t.Error("os pontos crus não podem ir no JSON")
	}
	elevations := route["elevations_m"].([]any)
	if len(elevations) != 3 || elevations[0] != 742.0 || elevations[1] != 746.0 || elevations[2] != 752.0 {
		t.Errorf("elevations_m = %v", elevations)
	}

	// A linha decodificada tem o mesmo número de pontos que as altitudes e
	// fica a menos de 0,2 m do original (docs/rota/README.md, seção 9).
	decoded, err := decodePolyline6(route["line"].(string))
	if err != nil {
		t.Fatal(err)
	}
	if len(decoded) != len(elevations) {
		t.Fatalf("linha com %d pontos e %d altitudes", len(decoded), len(elevations))
	}
	for i, p := range in.Route.Points {
		if d := distanceM(p, decoded[i]); d >= 0.2 {
			t.Errorf("ponto %d a %.3f m do original", i, d)
		}
	}

	point := got["stamp_points"].([]any)[0].(map[string]any)
	if point["lat"] != -23.5229 || point["lon"] != -46.1881 {
		t.Errorf("coordenadas do ponto de carimbo sem arredondar: %v, %v", point["lat"], point["lon"])
	}
	if v, ok := point["seal_label"]; !ok || v != nil {
		t.Errorf("seal_label vazio precisa sair como null, saiu %v (%v)", v, ok)
	}
	if in.StampPoints[0].Lat != -23.52290049 {
		t.Error("BuildPackage alterou o pacote de quem chamou")
	}
	poi := got["pois"].([]any)[0].(map[string]any)
	for _, field := range []string{"description", "phone"} {
		if v, ok := poi[field]; !ok || v != nil {
			t.Errorf("%s vazio precisa sair como null, saiu %v (%v)", field, v, ok)
		}
	}

	r, err := gzip.NewReader(bytes.NewReader(built.Gzip))
	if err != nil {
		t.Fatal(err)
	}
	plain, err := io.ReadAll(r)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(plain, built.JSON) {
		t.Error("o gzip descomprimido é diferente do JSON")
	}
}

func TestBuildPackageEmptyLists(t *testing.T) {
	built, err := BuildPackage(Package{Route: PackageRoute{Slug: "rota-da-luz", Version: 1}})
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{`"stages":[]`, `"stamp_points":[]`, `"pois":[]`, `"elevations_m":[]`, `"line":""`} {
		if !bytes.Contains(built.JSON, []byte(want)) {
			t.Errorf("JSON sem %s: %s", want, built.JSON)
		}
	}
}

func TestPackageETagFollowsContent(t *testing.T) {
	// Mesma versão da rota, um texto diferente: o ETag muda.
	a := samplePackage()
	b := samplePackage()
	other := "Leve 2 litros de água."
	b.Stages[0].Note = &other
	builtA, err := BuildPackage(a)
	if err != nil {
		t.Fatal(err)
	}
	builtB, err := BuildPackage(b)
	if err != nil {
		t.Fatal(err)
	}
	if builtA.ETag == builtB.ETag {
		t.Errorf("conteúdos diferentes com o mesmo ETag %s", builtA.ETag)
	}
	if got := PackageETag("rota-da-luz", 7, []byte("{}")); got != `W/"rota-da-luz-v7-44136fa355b3"` {
		t.Errorf("PackageETag = %s", got)
	}
}
