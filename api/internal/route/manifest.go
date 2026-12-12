package route

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"regexp"
	"unicode/utf8"
)

// Limites que dependem da precisão dos dados (decisão 0027): mais folgados
// enquanto a rota é provisória.
const (
	OffRouteProvisionalM = 300
	OffRouteOfficialM    = 80
	RadiusProvisionalM   = 300
	RadiusOfficialM      = 100
)

// MaxDistanceFromLineM é a maior distância da linha aceita para um ponto de
// carimbo ou apoio. Mais longe que isso quase sempre é coordenada trocada ou
// de outra cidade (docs/rota/README.md, seção 4.2).
const MaxDistanceFromLineM = 500

// maxNameLen é o tamanho máximo, em caracteres, dos nomes e das cidades.
const maxNameLen = 60

var slugPattern = regexp.MustCompile(`^[a-z0-9]+(-[a-z0-9]+)*$`)

// Manifest é a entrada do import-route que fica ao lado do GPX: quem é a
// rota, os pontos de carimbo e a lista das etapas (docs/rota/README.md,
// seções 2 e 4.3).
type Manifest struct {
	Slug string `json:"slug"`
	Name string `json:"name"`
	// Provisional diz se o traçado e os pontos são os provisórios
	// (decisão 0027). É obrigatório: o arquivo precisa dizer.
	Provisional *bool `json:"provisional"`
	// GPXFile é o caminho do GPX, relativo ao próprio manifesto.
	GPXFile     string       `json:"gpx_file"`
	StampPoints []StampPoint `json:"stamp_points"`
	Stages      []StageInput `json:"stages"`
}

// StampPoint é um ponto de carimbo como vem no manifesto.
type StampPoint struct {
	Slug      string  `json:"slug"`
	Town      string  `json:"town"`
	Name      string  `json:"name"`
	SealLabel *string `json:"seal_label,omitempty"`
	Lat       float64 `json:"lat"`
	Lon       float64 `json:"lon"`
	IsFinal   bool    `json:"is_final,omitempty"`
}

// StageInput é uma etapa como vem no manifesto: o número e as cidades. Os
// metros e as altitudes saem da linha.
type StageInput struct {
	Number    int     `json:"number"`
	StartTown string  `json:"start_town"`
	EndTown   string  `json:"end_town"`
	Note      *string `json:"note,omitempty"`
}

// IsProvisional diz se o manifesto é da rota provisória.
func (m Manifest) IsProvisional() bool {
	return m.Provisional != nil && *m.Provisional
}

// OffRouteM é a distância da linha que dispara o aviso de fora da rota.
func (m Manifest) OffRouteM() int {
	if m.IsProvisional() {
		return OffRouteProvisionalM
	}
	return OffRouteOfficialM
}

// RadiusM é o raio dos pontos de carimbo gravados a partir do manifesto.
func (m Manifest) RadiusM() int {
	if m.IsProvisional() {
		return RadiusProvisionalM
	}
	return RadiusOfficialM
}

// ParseManifest lê o manifesto em JSON e confere se ele é coerente.
// Campos desconhecidos são recusados, para um erro de digitação não passar
// em silêncio.
func ParseManifest(r io.Reader) (Manifest, error) {
	dec := json.NewDecoder(r)
	dec.DisallowUnknownFields()
	var m Manifest
	if err := dec.Decode(&m); err != nil {
		return Manifest{}, fmt.Errorf("manifesto: JSON inválido: %w", err)
	}
	if err := m.Validate(); err != nil {
		return Manifest{}, err
	}
	return m, nil
}

// Validate confere o manifesto antes de tocar no banco: nomes, pontos de
// carimbo e etapas em sequência, de cidade com ponto de carimbo a cidade com
// ponto de carimbo.
func (m Manifest) Validate() error {
	if !slugPattern.MatchString(m.Slug) {
		return fmt.Errorf("manifesto: slug %q inválido", m.Slug)
	}
	if err := checkName("name", m.Name); err != nil {
		return err
	}
	if m.Provisional == nil {
		return errors.New("manifesto: diga se a rota é provisória (provisional)")
	}
	if m.GPXFile == "" {
		return errors.New("manifesto: falta o gpx_file")
	}
	towns, err := m.validateStampPoints()
	if err != nil {
		return err
	}
	return m.validateStages(towns)
}

// validateStampPoints confere os pontos de carimbo e devolve, para cada
// cidade, quantos pontos ela tem.
func (m Manifest) validateStampPoints() (map[string]int, error) {
	if len(m.StampPoints) < 2 {
		return nil, errors.New("manifesto: a rota precisa de pelo menos 2 pontos de carimbo")
	}
	slugs := make(map[string]bool, len(m.StampPoints))
	towns := make(map[string]int, len(m.StampPoints))
	finals := 0
	for _, p := range m.StampPoints {
		if !slugPattern.MatchString(p.Slug) {
			return nil, fmt.Errorf("manifesto: ponto de carimbo com slug %q inválido", p.Slug)
		}
		if slugs[p.Slug] {
			return nil, fmt.Errorf("manifesto: ponto de carimbo %q repetido", p.Slug)
		}
		slugs[p.Slug] = true
		for field, value := range map[string]string{"town": p.Town, "name": p.Name} {
			if err := checkName(p.Slug+": "+field, value); err != nil {
				return nil, err
			}
		}
		if p.SealLabel != nil {
			if err := checkName(p.Slug+": seal_label", *p.SealLabel); err != nil {
				return nil, err
			}
		}
		if !validLatLon(p.Lat, p.Lon) {
			return nil, fmt.Errorf("manifesto: ponto de carimbo %q com coordenada inválida (%v, %v)", p.Slug, p.Lat, p.Lon)
		}
		if p.IsFinal {
			finals++
		}
		towns[p.Town]++
	}
	if finals > 1 {
		return nil, errors.New("manifesto: só um ponto de carimbo pode ser a chegada (is_final)")
	}
	return towns, nil
}

// validateStages confere que as etapas vêm numeradas 1, 2, 3…, que cada uma
// sai de onde a anterior chegou e que toda cidade de saída e de chegada tem
// um ponto de carimbo só.
func (m Manifest) validateStages(towns map[string]int) error {
	if len(m.Stages) == 0 {
		return errors.New("manifesto: a rota precisa de pelo menos 1 etapa")
	}
	for i, s := range m.Stages {
		if s.Number != i+1 {
			return fmt.Errorf("manifesto: etapa na posição %d com número %d; as etapas vão de 1 em 1, em ordem", i+1, s.Number)
		}
		for _, town := range []string{s.StartTown, s.EndTown} {
			switch towns[town] {
			case 0:
				return fmt.Errorf("manifesto: etapa %d: a cidade %q não tem ponto de carimbo", s.Number, town)
			case 1:
			default:
				return fmt.Errorf("manifesto: etapa %d: a cidade %q tem mais de um ponto de carimbo", s.Number, town)
			}
		}
		if s.StartTown == s.EndTown {
			return fmt.Errorf("manifesto: etapa %d sai e chega na mesma cidade", s.Number)
		}
		if i > 0 && m.Stages[i-1].EndTown != s.StartTown {
			return fmt.Errorf("manifesto: etapa %d sai de %q, mas a etapa %d chega em %q", s.Number, s.StartTown, i, m.Stages[i-1].EndTown)
		}
		if s.Note != nil {
			if n := utf8.RuneCountInString(*s.Note); n < 1 || n > 200 {
				return fmt.Errorf("manifesto: etapa %d: a nota precisa ter de 1 a 200 caracteres", s.Number)
			}
		}
	}
	return nil
}

func checkName(field, value string) error {
	if n := utf8.RuneCountInString(value); n < 1 || n > maxNameLen {
		return fmt.Errorf("manifesto: %s precisa ter de 1 a %d caracteres", field, maxNameLen)
	}
	return nil
}
