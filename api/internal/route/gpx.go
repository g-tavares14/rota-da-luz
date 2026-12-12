// Package route lê e confere os dados de entrada do import-route: o GPX da
// linha, a lista de etapas e os pontos de carimbo, além dos apoios
// hipotéticos da rota provisória. Também monta o pacote offline que o app
// baixa. Especificações: docs/rota/README.md e docs/pacote-offline/README.md.
package route

import (
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"math"
)

// Point é um ponto da linha da rota, com a altitude em metros.
type Point struct {
	Lat float64
	Lon float64
	Ele float64
}

// gpxFile é o pedaço do GPX 1.1 que interessa: trilhas (trk) e, se não
// houver, rotas (rte). Waypoints soltos (wpt) não fazem parte da linha.
type gpxFile struct {
	Tracks []struct {
		Segments []struct {
			Points []gpxPoint `xml:"trkpt"`
		} `xml:"trkseg"`
	} `xml:"trk"`
	Routes []struct {
		Points []gpxPoint `xml:"rtept"`
	} `xml:"rte"`
}

type gpxPoint struct {
	Lat float64  `xml:"lat,attr"`
	Lon float64  `xml:"lon,attr"`
	Ele *float64 `xml:"ele"`
}

// ParseGPX lê os pontos do GPX na ordem do arquivo: todos os segmentos de
// todas as trilhas, um atrás do outro. Sem trilha, lê a primeira rota.
//
// Todo ponto precisa de altitude: as etapas tiram dela a subida e as
// altitudes mínima e máxima (docs/rota/README.md, seção 4.3).
func ParseGPX(r io.Reader) ([]Point, error) {
	var f gpxFile
	if err := xml.NewDecoder(r).Decode(&f); err != nil {
		return nil, fmt.Errorf("gpx: arquivo inválido: %w", err)
	}

	var raw []gpxPoint
	for _, trk := range f.Tracks {
		for _, seg := range trk.Segments {
			raw = append(raw, seg.Points...)
		}
	}
	if len(raw) == 0 && len(f.Routes) > 0 {
		raw = f.Routes[0].Points
	}
	if len(raw) < 2 {
		return nil, errors.New("gpx: a linha precisa de pelo menos 2 pontos")
	}

	points := make([]Point, 0, len(raw))
	for i, p := range raw {
		if !validLatLon(p.Lat, p.Lon) {
			return nil, fmt.Errorf("gpx: ponto %d com coordenada inválida (%v, %v)", i+1, p.Lat, p.Lon)
		}
		if p.Ele == nil || math.IsNaN(*p.Ele) || math.IsInf(*p.Ele, 0) {
			return nil, fmt.Errorf("gpx: ponto %d sem altitude (<ele>)", i+1)
		}
		points = append(points, Point{Lat: p.Lat, Lon: p.Lon, Ele: *p.Ele})
	}
	return points, nil
}

// validLatLon confere se a coordenada existe no globo (e não é 0,0, que
// quase sempre é um ponto sem sinal de GPS).
func validLatLon(lat, lon float64) bool {
	if math.IsNaN(lat) || math.IsNaN(lon) {
		return false
	}
	if lat == 0 && lon == 0 {
		return false
	}
	return lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
}
