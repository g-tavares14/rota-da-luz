package route

import (
	"strings"
	"testing"
)

const testManifestJSON = `{
  "slug": "rota-da-luz",
  "name": "Rota da Luz",
  "provisional": true,
  "gpx_file": "rota.gpx",
  "stamp_points": [
    {"slug": "mogi-das-cruzes", "town": "Mogi das Cruzes", "name": "Centro de Mogi das Cruzes", "lat": -23.5229, "lon": -46.1881},
    {"slug": "guararema", "town": "Guararema", "name": "Centro de Guararema", "lat": -23.415, "lon": -46.035},
    {"slug": "aparecida", "town": "Aparecida", "name": "Santuário de Aparecida", "lat": -22.8513, "lon": -45.2342, "is_final": true}
  ],
  "stages": [
    {"number": 1, "start_town": "Mogi das Cruzes", "end_town": "Guararema", "note": "Pouca sombra."},
    {"number": 2, "start_town": "Guararema", "end_town": "Aparecida"}
  ]
}`

func TestParseManifest(t *testing.T) {
	m, err := ParseManifest(strings.NewReader(testManifestJSON))
	if err != nil {
		t.Fatalf("ParseManifest: %v", err)
	}
	if !m.IsProvisional() || m.OffRouteM() != OffRouteProvisionalM || m.RadiusM() != RadiusProvisionalM {
		t.Errorf("provisória: %v, off_route %d, raio %d", m.IsProvisional(), m.OffRouteM(), m.RadiusM())
	}
	if len(m.StampPoints) != 3 || !m.StampPoints[2].IsFinal || len(m.Stages) != 2 || *m.Stages[0].Note != "Pouca sombra." {
		t.Errorf("manifesto lido = %+v", m)
	}

	official := m
	official.Provisional = new(bool)
	if official.IsProvisional() || official.OffRouteM() != OffRouteOfficialM || official.RadiusM() != RadiusOfficialM {
		t.Errorf("oficial: off_route %d, raio %d", official.OffRouteM(), official.RadiusM())
	}
}

func TestParseManifestRejectsInvalid(t *testing.T) {
	cases := map[string]func(s string) string{
		"JSON quebrado": func(s string) string { return s[:10] },
		"campo desconhecido": func(s string) string {
			return strings.Replace(s, `"slug": "rota-da-luz"`, `"slug": "rota-da-luz", "nome": "x"`, 1)
		},
		"slug inválido":       func(s string) string { return strings.Replace(s, `"rota-da-luz"`, `"Rota da Luz!"`, 1) },
		"nome vazio":          func(s string) string { return strings.Replace(s, `"name": "Rota da Luz"`, `"name": ""`, 1) },
		"sem provisional":     func(s string) string { return strings.Replace(s, `"provisional": true,`, ``, 1) },
		"sem gpx_file":        func(s string) string { return strings.Replace(s, `"gpx_file": "rota.gpx",`, ``, 1) },
		"ponto com slug ruim": func(s string) string { return strings.Replace(s, `"guararema", "town"`, `"Guararema", "town"`, 1) },
		"ponto repetido":      func(s string) string { return strings.Replace(s, `"slug": "aparecida"`, `"slug": "guararema"`, 1) },
		"cidade vazia": func(s string) string {
			return strings.Replace(s, `"town": "Guararema", "name"`, `"town": "", "name"`, 1)
		},
		"selo vazio": func(s string) string {
			return strings.Replace(s, `"lat": -23.415`, `"seal_label": "", "lat": -23.415`, 1)
		},
		"coordenada inválida": func(s string) string { return strings.Replace(s, `"lat": -23.415`, `"lat": -123.415`, 1) },
		"duas chegadas": func(s string) string {
			return strings.Replace(s, `"lat": -23.415, "lon": -46.035}`, `"lat": -23.415, "lon": -46.035, "is_final": true}`, 1)
		},
		"sem etapas":          func(s string) string { return s[:strings.Index(s, `"stages"`)] + `"stages": []}` },
		"etapa fora de ordem": func(s string) string { return strings.Replace(s, `"number": 2`, `"number": 3`, 1) },
		"cidade sem carimbo": func(s string) string {
			return strings.Replace(s, `"end_town": "Aparecida"`, `"end_town": "Roseira"`, 1)
		},
		"etapa parada": func(s string) string {
			return strings.Replace(s, `"end_town": "Aparecida"`, `"end_town": "Guararema"`, 1)
		},
		"etapas sem sequência": func(s string) string {
			return strings.Replace(s, `"start_town": "Guararema"`, `"start_town": "Mogi das Cruzes"`, 1)
		},
		"nota vazia": func(s string) string { return strings.Replace(s, `"Pouca sombra."`, `""`, 1) },
		"um ponto de carimbo só": func(s string) string {
			a := strings.Index(s, `{"slug": "guararema"`)
			b := strings.Index(s, `{"slug": "aparecida"`)
			return s[:a] + s[b:]
		},
		"cidade com dois pontos": func(s string) string {
			return strings.Replace(s, `"town": "Aparecida"`, `"town": "Guararema"`, 1)
		},
	}
	for name, edit := range cases {
		t.Run(name, func(t *testing.T) {
			if _, err := ParseManifest(strings.NewReader(edit(testManifestJSON))); err == nil {
				t.Error("esperado erro")
			}
		})
	}
}
