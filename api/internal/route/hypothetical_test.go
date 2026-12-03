package route

import (
	"math"
	"strings"
	"testing"
)

func TestPathMeterAndHypotheticalPOIs(t *testing.T) {
	s := Stage{StartM: 1000, EndM: 3000}
	if m := PathMeter(s, 0.25); m != 1500 {
		t.Errorf("PathMeter = %v, esperado 1500", m)
	}
	if len(CityPOIs) != 4 || len(PathPOIs) != 4 {
		t.Fatalf("%d apoios por cidade e %d por etapa, esperado 4 e 4", len(CityPOIs), len(PathPOIs))
	}
	for _, p := range CityPOIs {
		if math.Hypot(p.DLat, p.DLon) != cityOffsetDeg {
			t.Errorf("%s deslocado (%v, %v)", p.Name, p.DLat, p.DLon)
		}
		if p.Kind == KindHealth && !strings.Contains(p.Description, "192") {
			t.Errorf("o apoio de saúde precisa mandar ligar para o 192: %q", p.Description)
		}
	}
}
