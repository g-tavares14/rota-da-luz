// Package incident define o pedido de ajuda e a última leitura disponível.
package incident

import (
	"encoding/json"
	"errors"
	"time"
	"uuid"
)

// ErrClosed impede que uma leitura tardia reabra um atendimento.
var ErrClosed = errors.New("ocorrência encerrada")

// State contém somente dados que o app precisa para acompanhar o atendimento.
type State struct {
	ID            string    `json:"id"`
	Status        string    `json:"status"`
	ReceivedAt    time.Time `json:"received_at"`
	ContactStatus string    `json:"contact_status"`
}

// Request separa a identidade do alerta das medidas opcionais do aparelho.
type Request struct {
	ID         string          `json:"id"`
	RecordedAt time.Time       `json:"recorded_at"`
	Battery    json.RawMessage `json:"battery_pct"`
	Position   json.RawMessage `json:"position"`
	WalkID     json.RawMessage `json:"walk_id"`
}

// Reading usa ponteiros para distinguir uma coordenada zero de um campo ausente.
type Reading struct {
	Lat      *float64   `json:"lat"`
	Lon      *float64   `json:"lon"`
	Accuracy *float64   `json:"accuracy_m"`
	At       *time.Time `json:"recorded_at"`
	Battery  *int       `json:"-"`
	WalkID   *uuid.UUID `json:"-"`
}

// ParseID aceita somente UUID v7 canônico, como os identificadores da fila.
func ParseID(value string) (uuid.UUID, bool) {
	id, err := uuid.Parse(value)
	return id, err == nil && id.String() == value && id[6]>>4 == 7 && id[8]>>6 == 2
}

// ValidTime exige o horário de captura em UTC.
func ValidTime(t time.Time) bool {
	_, offset := t.Zone()
	return !t.IsZero() && t.Year() > 0 && offset == 0
}

// Reading descarta telemetria inválida sem perder o pedido de ajuda.
func (r Request) Reading(now time.Time) Reading {
	var pos Reading
	if json.Unmarshal(r.Position, &pos) != nil || !pos.valid(now) {
		pos = Reading{}
	}
	var battery *int
	if json.Unmarshal(r.Battery, &battery) == nil && battery != nil && *battery >= 0 && *battery <= 100 {
		pos.Battery = battery
	}
	// Vínculo opcional: campo inválido não impede socorro nem autoriza acesso.
	var walk string
	if json.Unmarshal(r.WalkID, &walk) == nil {
		if id, ok := ParseID(walk); ok {
			pos.WalkID = &id
		}
	}
	return pos
}

func (r Reading) valid(now time.Time) bool {
	if r.At == nil || !ValidTime(*r.At) || r.At.After(now) || now.Sub(*r.At) > 5*time.Minute {
		return false
	}
	return r.Lat != nil && *r.Lat >= -90 && *r.Lat <= 90 && r.Lon != nil && *r.Lon >= -180 && *r.Lon <= 180 && r.Accuracy != nil && *r.Accuracy > 0
}
