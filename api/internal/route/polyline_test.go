package route

import (
	"errors"
	"math"
	"testing"
)

// decodePolyline6 é o caminho inverso, como o app faz (seção 3.1 da
// especificação do pacote).
func decodePolyline6(s string) ([]Point, error) {
	var points []Point
	var lat, lon int64
	i := 0
	next := func() (int64, error) {
		var u uint64
		var shift uint
		for {
			if i >= len(s) {
				return 0, errors.New("polyline cortado no meio")
			}
			c := uint64(s[i]) - 63
			i++
			u |= (c & 0x1f) << shift
			shift += 5
			if c < 0x20 {
				break
			}
		}
		if u&1 == 1 {
			return int64(^(u >> 1)), nil
		}
		return int64(u >> 1), nil
	}
	for i < len(s) {
		dLat, err := next()
		if err != nil {
			return nil, err
		}
		dLon, err := next()
		if err != nil {
			return nil, err
		}
		lat, lon = lat+dLat, lon+dLon
		points = append(points, Point{Lat: float64(lat) / polylineFactor, Lon: float64(lon) / polylineFactor})
	}
	return points, nil
}

func TestEncodePolyline6Reference(t *testing.T) {
	// O exemplo da documentação do Google, com 6 casas em vez de 5: é o que
	// o OSRM devolve com geometries=polyline6 para os mesmos pontos.
	points := []Point{{Lat: 38.5, Lon: -120.2}, {Lat: 40.7, Lon: -120.95}, {Lat: 43.252, Lon: -126.453}}
	const want = "_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI"
	if got := EncodePolyline6(points); got != want {
		t.Errorf("EncodePolyline6() = %q, quer %q", got, want)
	}
	if got := EncodePolyline6(nil); got != "" {
		t.Errorf("EncodePolyline6(nil) = %q, quer vazio", got)
	}
}

func TestPolyline6RoundTrip(t *testing.T) {
	// Pontos da rota com mais casas do que o polyline guarda, subindo e
	// descendo, para cobrir diferenças positivas e negativas.
	points := []Point{
		{Lat: -23.5229123, Lon: -46.1881456},
		{Lat: -23.5228001, Lon: -46.1879999},
		{Lat: -23.5231777, Lon: -46.1885111},
		{Lat: -22.8513, Lon: -45.2342},
		{Lat: -22.8513004, Lon: -45.2342004},
	}
	decoded, err := decodePolyline6(EncodePolyline6(points))
	if err != nil {
		t.Fatal(err)
	}
	if len(decoded) != len(points) {
		t.Fatalf("decodificou %d pontos, quer %d", len(decoded), len(points))
	}
	for i, p := range points {
		if d := distanceM(p, decoded[i]); d >= 0.2 {
			t.Errorf("ponto %d decodificado a %.3f m do original", i, d)
		}
	}
}

// distanceM é a distância aproximada entre dois pontos próximos, em metros.
func distanceM(a, b Point) float64 {
	const metersPerDegree = 111_320.0
	dLat := (a.Lat - b.Lat) * metersPerDegree
	dLon := (a.Lon - b.Lon) * metersPerDegree * math.Cos(a.Lat*math.Pi/180)
	return math.Hypot(dLat, dLon)
}

func TestPolylineDigits(t *testing.T) {
	if len(polylineDigits) != 64 {
		t.Fatalf("%d caracteres, quer 64", len(polylineDigits))
	}
	for i := range len(polylineDigits) {
		if polylineDigits[i] != byte(63+i) {
			t.Errorf("polylineDigits[%d] = %q, quer %q", i, polylineDigits[i], rune(63+i))
		}
	}
}
