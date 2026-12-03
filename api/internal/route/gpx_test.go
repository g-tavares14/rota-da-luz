package route

import (
	"strings"
	"testing"
)

const testGPX = `<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="teste" xmlns="http://www.topografix.com/GPX/1/1">
  <wpt lat="-23.0" lon="-46.0"><name>solto</name></wpt>
  <trk><name>teste</name>
    <trkseg>
      <trkpt lat="-23.5229" lon="-46.1881"><ele>742</ele></trkpt>
      <trkpt lat="-23.5230" lon="-46.1870"><ele>745.5</ele></trkpt>
    </trkseg>
    <trkseg>
      <trkpt lat="-23.5231" lon="-46.1860"><ele>751</ele></trkpt>
    </trkseg>
  </trk>
</gpx>`

func TestParseGPXReadsTrackPointsInOrder(t *testing.T) {
	points, err := ParseGPX(strings.NewReader(testGPX))
	if err != nil {
		t.Fatalf("ParseGPX: %v", err)
	}
	want := []Point{
		{Lat: -23.5229, Lon: -46.1881, Ele: 742},
		{Lat: -23.5230, Lon: -46.1870, Ele: 745.5},
		{Lat: -23.5231, Lon: -46.1860, Ele: 751},
	}
	if len(points) != len(want) {
		t.Fatalf("%d pontos, esperado %d", len(points), len(want))
	}
	for i := range want {
		if points[i] != want[i] {
			t.Errorf("ponto %d = %+v, esperado %+v", i, points[i], want[i])
		}
	}
}

func TestParseGPXReadsRouteWithoutTrack(t *testing.T) {
	gpx := `<gpx><rte>
		<rtept lat="-23.1" lon="-46.1"><ele>10</ele></rtept>
		<rtept lat="-23.2" lon="-46.2"><ele>20</ele></rtept>
	</rte></gpx>`
	points, err := ParseGPX(strings.NewReader(gpx))
	if err != nil {
		t.Fatalf("ParseGPX: %v", err)
	}
	if len(points) != 2 || points[1].Ele != 20 {
		t.Errorf("pontos = %+v", points)
	}
}

func TestParseGPXRejectsBadFiles(t *testing.T) {
	cases := map[string]string{
		"XML quebrado":        `<gpx><trk>`,
		"um ponto só":         `<gpx><trk><trkseg><trkpt lat="-23" lon="-46"><ele>1</ele></trkpt></trkseg></trk></gpx>`,
		"sem altitude":        `<gpx><trk><trkseg><trkpt lat="-23" lon="-46"><ele>1</ele></trkpt><trkpt lat="-23.1" lon="-46"/></trkseg></trk></gpx>`,
		"altitude inválida":   `<gpx><trk><trkseg><trkpt lat="-23" lon="-46"><ele>1</ele></trkpt><trkpt lat="-23.1" lon="-46"><ele>NaN</ele></trkpt></trkseg></trk></gpx>`,
		"latitude fora":       `<gpx><trk><trkseg><trkpt lat="-123" lon="-46"><ele>1</ele></trkpt><trkpt lat="-23.1" lon="-46"><ele>1</ele></trkpt></trkseg></trk></gpx>`,
		"ponto 0,0 sem GPS":   `<gpx><trk><trkseg><trkpt lat="0" lon="0"><ele>1</ele></trkpt><trkpt lat="-23.1" lon="-46"><ele>1</ele></trkpt></trkseg></trk></gpx>`,
		"só waypoints soltos": `<gpx><wpt lat="-23" lon="-46"/><wpt lat="-23.1" lon="-46"/></gpx>`,
	}
	for name, gpx := range cases {
		t.Run(name, func(t *testing.T) {
			if _, err := ParseGPX(strings.NewReader(gpx)); err == nil {
				t.Error("esperado erro")
			}
		})
	}
}
