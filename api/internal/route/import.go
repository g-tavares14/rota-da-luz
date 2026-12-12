package route

import (
	"fmt"
	"strings"
)

// Import é tudo o que o import-route grava de uma vez: o manifesto, os pontos
// do GPX e de onde eles vieram.
type Import struct {
	Manifest Manifest
	Line     []Point
	// SourceFile é o nome do GPX importado e SourceSHA256 o SHA-256 dele, em
	// hexadecimal: dizem qual versão do arquivo está no banco.
	SourceFile   string
	SourceSHA256 string
	// ReplaceStampPoints troca os pontos de carimbo do banco pelos do
	// manifesto. Sem ela, depois da primeira carga os pontos só mudam pelo
	// painel, e o import-route só recalcula o route_m deles.
	ReplaceStampPoints bool
}

// ImportResult resume o que o import-route fez.
type ImportResult struct {
	RouteID int16
	// Created diz se a rota foi criada agora; Changed, se algo mudou no banco
	// (rota, etapas, pontos de carimbo ou apoios).
	Created bool
	Changed bool
	Version int
	LengthM int
	// LinePoints é quantos pontos a linha tem depois de simplificada.
	LinePoints  int
	Stages      []Stage
	StampPoints int
	POIs        int
	// HypotheticalPOIs é quantos apoios hipotéticos foram gerados agora.
	HypotheticalPOIs int
}

// FarPlace é um lugar longe demais da linha.
type FarPlace struct {
	// What diz o que é e qual é ("ponto de carimbo paraibuna").
	What      string
	DistanceM int
}

// TooFarError lista os lugares a mais de MaxDistanceFromLineM da linha.
// Quando ele acontece, nada é gravado.
type TooFarError struct {
	Places []FarPlace
}

func (e *TooFarError) Error() string {
	parts := make([]string, len(e.Places))
	for i, p := range e.Places {
		parts[i] = fmt.Sprintf("%s (%d m)", p.What, p.DistanceM)
	}
	return fmt.Sprintf("a mais de %d m da linha, nada foi gravado: %s",
		MaxDistanceFromLineM, strings.Join(parts, "; "))
}
