package stamp

import (
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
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
