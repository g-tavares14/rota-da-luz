package route

import "testing"

func TestElevationStats(t *testing.T) {
	cases := []struct {
		name               string
		samples            []float64
		ascent, minA, maxA int
	}{
		{"vazia", nil, 0, 0, 0},
		{"rampa de 100 m", []float64{500, 525, 550, 575, 600}, 100, 500, 600},
		{"sobe e desce", []float64{500, 540, 520, 560, 510}, 80, 500, 560},
		{"só descida", []float64{900.4, 800, 700.6}, 0, 701, 900},
	}
	for _, c := range cases {
		ascent, minA, maxA := ElevationStats(c.samples)
		if ascent != c.ascent || minA != c.minA || maxA != c.maxA {
			t.Errorf("%s: (%d, %d, %d), esperado (%d, %d, %d)", c.name, ascent, minA, maxA, c.ascent, c.minA, c.maxA)
		}
	}
}

func TestCheckStagesCover(t *testing.T) {
	ok := []Stage{{Number: 1, StartM: 0, EndM: 100}, {Number: 2, StartM: 100, EndM: 250}}
	if err := CheckStagesCover(ok, 250); err != nil {
		t.Errorf("etapas certas: %v", err)
	}
	cases := map[string]struct {
		stages []Stage
		length int
	}{
		"nenhuma":         {nil, 250},
		"não começa no 0": {[]Stage{{Number: 1, StartM: 5, EndM: 250}}, 250},
		"buraco":          {[]Stage{{Number: 1, StartM: 0, EndM: 100}, {Number: 2, StartM: 110, EndM: 250}}, 250},
		"tamanho zero":    {[]Stage{{Number: 1, StartM: 0, EndM: 0}, {Number: 2, StartM: 0, EndM: 250}}, 250},
		"sobra no fim":    {ok, 300},
	}
	for name, c := range cases {
		if err := CheckStagesCover(c.stages, c.length); err == nil {
			t.Errorf("%s: esperado erro", name)
		}
	}
}
