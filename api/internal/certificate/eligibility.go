// Package certificate avalia as passagens para o certificado, sem decidir
// pedidos nem emitir documentos.
package certificate

import (
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// Points devolve os identificadores das nove cidades na ordem da rota
// (docs/rota, seção 1). Roseira não é extremo de etapa, mas também conta.
func Points() [9]string {
	return [...]string{
		"mogi-das-cruzes", "guararema", "santa-branca", "paraibuna",
		"redencao-da-serra", "taubate", "pindamonhangaba", "roseira", "aparecida",
	}
}

// Passage é a projeção de stamps, stamp_reviews, stamp_points e routes no
// servidor. Não vem do app. Provisional já inclui divergências de versão
// na sincronização; NeedsReview já considera o ritmo da modalidade.
type Passage struct {
	AccountID        uuid.UUID
	RouteSlug        string
	RouteProvisional bool
	PointSlug        string
	PointProvisional bool
	IsFinal          bool
	Provisional      bool
	Method           string
	NeedsReview      bool
	Decision         string
}

// Issue aponta o que a equipe precisa conferir, sem dados do peregrino.
type Issue struct {
	Point  string
	Reason string
}

// Evaluate devolve as pendências na ordem da rota. Sem pendências, o
// conjunto é elegível para liberação automática. Não substitui uma decisão
// sobre o certificado: reavaliar somente os carimbos não decide o pedido.
func Evaluate(account uuid.UUID, passages []Passage) []Issue {
	points := Points()
	byPoint := make(map[string]string, len(points))
	for _, p := range passages {
		if !p.officialFor(account) {
			continue
		}
		reason := p.issue()
		if previous, found := byPoint[p.PointSlug]; found && previous != reason {
			reason = "passagens oficiais divergentes"
		}
		byPoint[p.PointSlug] = reason
	}
	var issues []Issue
	for _, point := range points {
		reason, found := byPoint[point]
		if !found {
			reason = "falta o carimbo oficial"
		}
		if reason != "" {
			issues = append(issues, Issue{point, reason})
		}
	}
	return issues
}

// Um teste pode coexistir com o oficial no mesmo ponto. Nunca o
// substitui, independentemente da ordem de sincronização.
func (p Passage) officialFor(account uuid.UUID) bool {
	return account != (uuid.UUID{}) && p.AccountID == account && p.RouteSlug == route.MainSlug &&
		!p.RouteProvisional && !p.PointProvisional && !p.Provisional
}

func (p Passage) issue() string {
	switch {
	case p.IsFinal != (p.PointSlug == "aparecida"):
		return "conferir ponto de chegada"
	case p.Decision == "rejected":
		return "carimbo recusado pela associação"
	case p.Decision == "approved":
		return ""
	case p.Decision != "":
		return "conferir decisão do carimbo"
	case p.Method == "manual":
		return "código digitado aguardando conferência"
	case p.NeedsReview:
		return "sinais combinados aguardando revisão"
	case p.Method == "gps" || p.Method == "qr":
		return ""
	default:
		return "conferir método do carimbo"
	}
}
