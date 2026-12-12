package route

import (
	"math"
	"strings"
)

// polylineFactor é o fator do polyline6: 6 casas decimais, ~0,1 m
// (docs/pacote-offline/README.md, seção 3.1).
const polylineFactor = 1e6

// EncodePolyline6 codifica a latitude e a longitude dos pontos (a altitude
// fica de fora) no formato encoded polyline do Google com fator 1e6 (o
// polyline6 do OSRM e do Valhalla): cada ponto vira a diferença para o
// anterior, latitude antes da longitude, em grupos de 5 bits.
func EncodePolyline6(points []Point) string {
	var b strings.Builder
	// Cada coordenada ocupa em média 3 ou 4 caracteres numa linha densa.
	b.Grow(len(points) * 8)
	var prevLat, prevLon int64
	for _, p := range points {
		lat := int64(math.Round(p.Lat * polylineFactor))
		lon := int64(math.Round(p.Lon * polylineFactor))
		writePolylineValue(&b, lat-prevLat)
		writePolylineValue(&b, lon-prevLon)
		prevLat, prevLon = lat, lon
	}
	return b.String()
}

// polylineDigits são os 64 caracteres do polyline, do '?' (63) ao '~'
// (126): o grupo de 5 bits g, com ou sem o 0x20 da continuação, vira
// polylineDigits[g].
const polylineDigits = "?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"

// writePolylineValue escreve uma diferença: desloca 1 bit para a esquerda,
// inverte tudo se era negativa e quebra em grupos de 5 bits, do menos para o
// mais significativo, com 0x20 nos grupos que têm continuação. As diferenças
// são de coordenadas × 1e6, longe do limite do int64.
func writePolylineValue(b *strings.Builder, v int64) {
	z := v << 1
	if v < 0 {
		z = ^z
	}
	for z >= 0x20 {
		b.WriteByte(polylineDigits[0x20|(z&0x1f)])
		z >>= 5
	}
	b.WriteByte(polylineDigits[z])
}
