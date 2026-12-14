// Package stamp valida os comprovantes enviados pelo passaporte.
package stamp

import (
	"bytes"
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"errors"
	"regexp"
	"strings"
	"time"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
)

// Item é o envelope da fila. Um campo inválido não deve perder o restante do lote.
type Item struct {
	ID         string    `json:"id"`
	Type       string    `json:"type"`
	RecordedAt time.Time `json:"recorded_at"`
	Data       Evidence  `json:"data"`
	Position   *Position `json:"position,omitempty"`
}

// Evidence não contém a posição do peregrino.
type Evidence struct {
	Route       string   `json:"route,omitempty"`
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
		ID   string `json:"id"`
		Type string `json:"type"`
	}
	_ = json.Unmarshal(raw, &header)
	r := Result{ID: header.ID, Status: "rejected", Error: "invalid_item"}
	if _, ok := incident.ParseID(header.ID); !ok {
		return Item{}, r
	}
	if header.Type == CertificateRequest {
		return decodeCertificate(raw, r)
	}
	if header.Type == "position" {
		return decodePosition(raw, r)
	}
	if json.Unmarshal(raw, &i) != nil || i.Type != "stamp" || i.Position != nil {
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

// Position é o único conteúdo aceito no data de um item position.
type Position struct {
	WalkID   string   `json:"walk_id"`
	Lat      *float64 `json:"lat"`
	Lon      *float64 `json:"lon"`
	Accuracy float64  `json:"accuracy_m"`
}

func decodePosition(raw json.RawMessage, rejected Result) (Item, Result) {
	var body struct {
		ID         string    `json:"id"`
		Type       string    `json:"type"`
		RecordedAt time.Time `json:"recorded_at"`
		Data       Position  `json:"data"`
	}
	decoder := json.NewDecoder(bytes.NewReader(raw))
	decoder.DisallowUnknownFields()
	if decoder.Decode(&body) != nil {
		return Item{}, rejected
	}
	if !incident.ValidTime(body.RecordedAt) {
		rejected.Error = "invalid_recorded_at"
		return Item{}, rejected
	}
	p := body.Data
	if _, ok := incident.ParseID(p.WalkID); !ok || p.Lat == nil || *p.Lat < -90 || *p.Lat > 90 ||
		p.Lon == nil || *p.Lon < -180 || *p.Lon > 180 || p.Accuracy <= 0 {
		return Item{}, rejected
	}
	return Item{ID: body.ID, Type: body.Type, RecordedAt: body.RecordedAt, Position: &p}, Result{ID: body.ID}
}

// CertificateRequest é exclusivo do laboratório e do endpoint de saída.
const CertificateRequest = "certificate_request"

func decodeCertificate(raw json.RawMessage, rejected Result) (Item, Result) {
	var body struct {
		ID         string    `json:"id"`
		Type       string    `json:"type"`
		RecordedAt time.Time `json:"recorded_at"`
		Data       struct {
			Route   string `json:"route"`
			Version int32  `json:"version"`
		} `json:"data"`
	}
	d := json.NewDecoder(bytes.NewReader(raw))
	d.DisallowUnknownFields()
	if d.Decode(&body) != nil || body.Data.Route != "rota-da-luz" || body.Data.Version < 1 {
		return Item{}, rejected
	}
	if !incident.ValidTime(body.RecordedAt) {
		rejected.Error = "invalid_recorded_at"
		return Item{}, rejected
	}
	return Item{ID: body.ID, Type: body.Type, RecordedAt: body.RecordedAt, Data: Evidence{Route: body.Data.Route, Version: body.Data.Version}}, Result{ID: body.ID}
}
