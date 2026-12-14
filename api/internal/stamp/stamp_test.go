package stamp

import (
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"strings"
	"testing"
	"time"
	"uuid"
)

func TestDecode(t *testing.T) {
	public, private, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	key, err := PublicKey(base64.StdEncoding.EncodeToString(public))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := PublicKey("ruim"); err == nil {
		t.Fatal("chave inválida")
	}
	test := true
	payload := "v1.1.rota-da-luz.alfa.test"
	i := Item{ID: uuid.NewV7().String(), Type: "stamp", RecordedAt: time.Now(), Data: Evidence{Point: "alfa", Method: "qr", Version: 1, Provisional: &test, QR: payload + "." + base64.RawURLEncoding.EncodeToString(ed25519.Sign(private, []byte(payload)))}}
	check := func(valid bool) {
		t.Helper()
		raw, _ := json.Marshal(i)
		_, result := Decode(raw, key)
		if (result.Error == "") != valid {
			t.Fatal(result)
		}
	}
	check(true)
	i.Data.Point = "beta"
	check(false)
	i.Data.Method = "manual"
	i.Data.Code = "123456"
	check(true)
	i.Data.Method = "gps"
	check(false)
	i.RecordedAt = time.Time{}
	check(false)
	i.ID = "inválido"
	check(false)
}

func TestPositionContract(t *testing.T) {
	const raw = `{"id":"019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10","type":"position","recorded_at":"2026-12-14T11:00:00Z","data":{"walk_id":"019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d11","lat":0,"lon":0,"accuracy_m":8}}`
	item, r := Decode([]byte(raw), nil)
	if r.Error != "" || item.Position == nil || *item.Position.Lat != 0 || *item.Position.Lon != 0 {
		t.Fatal("zero é coordenada válida")
	}
	for _, tc := range []struct{ field, replacement string }{
		{`"lat":0`, `"lat":91`}, {`"lon":0`, `"lon":-181`}, {`"lat":0,`, ""}, {`"lon":0`, `"lon":null`},
		{`"accuracy_m":8`, `"accuracy_m":0`}, {`"walk_id"`, `"account_id"`}, {"5d11", "oops"},
		{"00Z", "00+01:00"}, {`"accuracy_m":8`, `"accuracy_m":8,"phone":"teste"`},
	} {
		if _, result := Decode([]byte(strings.Replace(raw, tc.field, tc.replacement, 1)), nil); result.Status != "rejected" {
			t.Fatal(tc)
		}
	}
}
