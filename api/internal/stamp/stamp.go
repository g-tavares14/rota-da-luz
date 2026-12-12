// Package stamp valida os comprovantes enviados pelo passaporte.
package stamp

import (
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"errors"
	"regexp"
	"strings"
	"time"
	"uuid"
)

// Item é o envelope da fila. Um campo inválido não deve perder o restante do lote.
type Item struct {
	ID         string    `json:"id"`
	Type       string    `json:"type"`
	RecordedAt time.Time `json:"recorded_at"`
	Data       Evidence  `json:"data"`
}

// Evidence não contém a posição do peregrino.
type Evidence struct {
	Point       string   `json:"point"`
	Version     int32    `json:"version"`
	Provisional *bool    `json:"provisional"`
	Method      string   `json:"method"`
	Distance    *float64 `json:"distance_m"`
	Accuracy    *float64 `json:"accuracy_m"`
	QR          string   `json:"qr"`
	Code        string   `json:"code"`
}

// Result mantém a ordem do pedido.
type Result struct {
	ID     string `json:"id"`
	Status string `json:"status"`
	Error  string `json:"error,omitempty"`
}

var (
	slug   = regexp.MustCompile(`^[a-z0-9]+(-[a-z0-9]+)*$`)
	digits = regexp.MustCompile(`^[0-9]{6,12}$`)
)

// PublicKey permite operar só com GPS e digitação se a associação ainda não emitiu QR.
func PublicKey(encoded string) (ed25519.PublicKey, error) {
	if encoded == "" {
		return nil, nil
	}
	raw, err := base64.StdEncoding.DecodeString(encoded)
	if err != nil || len(raw) != ed25519.PublicKeySize {
		return nil, errors.New("STAMP_PUBLIC_KEY inválida")
	}
	return raw, nil
}

func (e Evidence) validQR(key ed25519.PublicKey) bool {
	env := "official"
	if *e.Provisional {
		env = "test"
	}
	payload := "v1.1.rota-da-luz." + e.Point + "." + env
	encoded, ok := strings.CutPrefix(e.QR, payload+".")
	if !ok || len(encoded) != 86 || len(key) != ed25519.PublicKeySize {
		return false
	}
	sig, err := base64.RawURLEncoding.Strict().DecodeString(encoded)
	return err == nil && ed25519.Verify(key, []byte(payload), sig)
}

func (e Evidence) valid(key ed25519.PublicKey) bool {
	if e.Version < 1 || e.Provisional == nil || len(e.Point) > 100 || !slug.MatchString(e.Point) {
		return false
	}
	switch e.Method {
	case "gps":
		return e.Distance != nil && *e.Distance >= 0 && *e.Distance <= 1000 && e.Accuracy != nil && *e.Accuracy > 0 && *e.Accuracy <= 1000
	case "qr":
		return e.validQR(key)
	case "manual":
		return digits.MatchString(e.Code)
	}
	return false
}

// Decode separa erros de contrato dos sinais para revisão da associação.
func Decode(raw json.RawMessage, key ed25519.PublicKey) (Item, Result) {
	var i Item
	var header struct {
		ID string `json:"id"`
	}
	_ = json.Unmarshal(raw, &header)
	r := Result{ID: header.ID, Status: "rejected", Error: "invalid_item"}
	id, err := uuid.Parse(header.ID)
	if err != nil || id.String() != header.ID || id[6]>>4 != 7 || id[8]>>6 != 2 || json.Unmarshal(raw, &i) != nil || i.Type != "stamp" {
		return Item{}, r
	}
	if i.RecordedAt.IsZero() {
		r.Error = "invalid_recorded_at"
		return Item{}, r
	}
	if !i.Data.valid(key) {
		r.Error = "invalid_stamp"
		return Item{}, r
	}
	// Nunca persistir conteúdo arbitrário de um QR ou campos de outro método.
	i.Data.QR = ""
	if i.Data.Method != "manual" {
		i.Data.Code = ""
	}
	if i.Data.Method != "gps" {
		i.Data.Distance = nil
		i.Data.Accuracy = nil
	}
	return i, Result{ID: i.ID}
}
