package route

import (
	"bytes"
	"compress/gzip"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math"
	"slices"

	"github.com/g-tavares14/rota-da-luz/api/internal/emergency"
)

// PackageFormat é o número do formato do pacote offline, no campo format do
// corpo: diz ao app o que esperar dos campos. Soma 1 quando os campos mudam;
// o 2 acrescentou emergency_numbers e first_aid (F2.5) e o 3, o map (F2.6).
// O ETag não depende dele: muda com qualquer byte do JSON
// (docs/pacote-offline/README.md, seção 4).
const PackageFormat = 3

// MainSlug é a rota servida em GET /v1/route/package. Hoje só existe ela.
const MainSlug = "rota-da-luz"

// MapURL é o endereço do mapa offline, anunciado no campo map do pacote
// (docs/mapa-offline/README.md, seção 4.2).
const MapURL = "/v1/route/map"

// coordFactor arredonda latitude e longitude para 6 casas (~0,1 m).
const coordFactor = 1e6

// Package é o pacote offline: tudo o que o app precisa para a caminhada sem
// internet (docs/rota/README.md, seção 6, e docs/pacote-offline/README.md,
// seção 3). Format é preenchido por BuildPackage; os números de emergência e
// os primeiros socorros vêm do conteúdo embutido na API (internal/emergency),
// e o Map, do arquivo do mapa offline (nil quando a API subiu sem ele).
type Package struct {
	Format           int                 `json:"format"`
	Route            PackageRoute        `json:"route"`
	Stages           []PackageStage      `json:"stages"`
	StampPoints      []PackageStampPoint `json:"stamp_points"`
	POIs             []PackagePOI        `json:"pois"`
	EmergencyNumbers []emergency.Number  `json:"emergency_numbers"`
	FirstAid         []emergency.Topic   `json:"first_aid"`
	Map              *PackageMap         `json:"map"`
}

// PackageMap é o mapa offline no pacote: onde baixar e como conferir o
// arquivo (docs/mapa-offline/README.md, seção 5).
type PackageMap struct {
	URL         string `json:"url"`
	Bytes       int64  `json:"bytes"`
	SHA256      string `json:"sha256"`
	MinZoom     int    `json:"min_zoom"`
	MaxZoom     int    `json:"max_zoom"`
	Attribution string `json:"attribution"`
}

// PackageRoute é a rota no pacote. Points é a linha lida do banco; Line e
// ElevationsM saem dela em BuildPackage.
type PackageRoute struct {
	Slug        string  `json:"slug"`
	Name        string  `json:"name"`
	Version     int     `json:"version"`
	Provisional bool    `json:"provisional"`
	LengthM     int     `json:"length_m"`
	OffRouteM   int     `json:"off_route_m"`
	Line        string  `json:"line"`
	ElevationsM []int   `json:"elevations_m"`
	Points      []Point `json:"-"`
}

// PackageStage é uma etapa no pacote.
type PackageStage struct {
	Number    int     `json:"number"`
	StartTown string  `json:"start_town"`
	EndTown   string  `json:"end_town"`
	StartM    int     `json:"start_m"`
	EndM      int     `json:"end_m"`
	AscentM   int     `json:"ascent_m"`
	MinAltM   int     `json:"min_alt_m"`
	MaxAltM   int     `json:"max_alt_m"`
	Note      *string `json:"note"`
}

// PackageStampPoint é um ponto de carimbo no pacote.
type PackageStampPoint struct {
	ID          string  `json:"id"`
	Slug        string  `json:"slug"`
	Town        string  `json:"town"`
	Name        string  `json:"name"`
	SealLabel   *string `json:"seal_label"`
	Lat         float64 `json:"lat"`
	Lon         float64 `json:"lon"`
	RadiusM     int     `json:"radius_m"`
	RouteM      int     `json:"route_m"`
	IsFinal     bool    `json:"is_final"`
	Provisional bool    `json:"provisional"`
}

// PackagePOI é um apoio no pacote.
type PackagePOI struct {
	ID          string  `json:"id"`
	Kind        string  `json:"kind"`
	Name        string  `json:"name"`
	Description *string `json:"description"`
	Phone       *string `json:"phone"`
	Lat         float64 `json:"lat"`
	Lon         float64 `json:"lon"`
	RouteM      int     `json:"route_m"`
	Provisional bool    `json:"provisional"`
}

// BuiltPackage é o pacote pronto para servir: o JSON, o mesmo JSON com gzip
// e o ETag da versão.
type BuiltPackage struct {
	Version int
	ETag    string
	JSON    []byte
	Gzip    []byte
}

// etagDigestLen é quantos caracteres hexadecimais do SHA-256 do JSON vão no
// ETag: 48 bits, o bastante para duas versões nunca coincidirem na prática.
const etagDigestLen = 12

// PackageETag é o ETag do pacote de uma versão da rota:
// W/"<slug>-v<versão>-<resumo>", com o começo do SHA-256 do JSON. Muda com
// qualquer byte do pacote, venha do banco ou do código. É fraco porque o
// mesmo pacote sai com e sem gzip (docs/pacote-offline/README.md, seção 4).
func PackageETag(slug string, version int, body []byte) string {
	sum := sha256.Sum256(body)
	return fmt.Sprintf(`W/"%s-v%d-%s"`, slug, version, hex.EncodeToString(sum[:])[:etagDigestLen])
}

// BuildPackage codifica a linha em polyline6 com as altitudes ao lado,
// arredonda as coordenadas para 6 casas e gera o JSON e o gzip. Listas
// vazias saem como [] e não como null. As listas de p não são alteradas.
func BuildPackage(p Package) (*BuiltPackage, error) {
	p.Format = PackageFormat
	p.Route.Line = EncodePolyline6(p.Route.Points)
	p.Route.ElevationsM = make([]int, len(p.Route.Points))
	for i, pt := range p.Route.Points {
		p.Route.ElevationsM[i] = int(math.Round(pt.Ele))
	}
	p.Stages = nonNil(p.Stages)
	p.StampPoints = nonNil(slices.Clone(p.StampPoints))
	p.POIs = nonNil(slices.Clone(p.POIs))
	p.EmergencyNumbers = nonNil(p.EmergencyNumbers)
	p.FirstAid = nonNil(p.FirstAid)
	for i := range p.StampPoints {
		p.StampPoints[i].Lat = roundCoord(p.StampPoints[i].Lat)
		p.StampPoints[i].Lon = roundCoord(p.StampPoints[i].Lon)
	}
	for i := range p.POIs {
		p.POIs[i].Lat = roundCoord(p.POIs[i].Lat)
		p.POIs[i].Lon = roundCoord(p.POIs[i].Lon)
	}

	body, err := json.Marshal(p)
	if err != nil {
		return nil, fmt.Errorf("route: gerar o JSON do pacote: %w", err)
	}
	// Comprime uma vez por versão, então vale o nível máximo.
	var gz bytes.Buffer
	w, err := gzip.NewWriterLevel(&gz, gzip.BestCompression)
	if err != nil {
		return nil, fmt.Errorf("route: comprimir o pacote: %w", err)
	}
	if _, err := w.Write(body); err != nil {
		return nil, fmt.Errorf("route: comprimir o pacote: %w", err)
	}
	if err := w.Close(); err != nil {
		return nil, fmt.Errorf("route: comprimir o pacote: %w", err)
	}
	return &BuiltPackage{
		Version: p.Route.Version,
		ETag:    PackageETag(p.Route.Slug, p.Route.Version, body),
		JSON:    body,
		Gzip:    gz.Bytes(),
	}, nil
}

func roundCoord(v float64) float64 {
	return math.Round(v*coordFactor) / coordFactor
}

// nonNil troca a lista nula por uma vazia, que vira [] no JSON.
func nonNil[T any](s []T) []T {
	if s == nil {
		return []T{}
	}
	return s
}
