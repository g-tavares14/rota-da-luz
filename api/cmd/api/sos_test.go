package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

type testNotice struct {
	calls       int
	phone, text string
}

func (n *testNotice) Send(_ context.Context, phone, text string) error {
	n.calls++
	n.phone, n.text = phone, text
	if n.calls > 1 {
		return errors.New("simulador indisponível")
	}
	return nil
}

// TestSOSLocal usa um servidor HTTP local, sessão do app e PostGIS reais.
// Os códigos e os avisos saem exclusivamente pelos simuladores em memória.
func TestSOSLocal(t *testing.T) {
	ctx := t.Context()
	db, err := postgres.Connect(ctx, testSchemaURL(t))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var logs bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&logs, nil))
	if err = postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		t.Fatal(err)
	}
	cipher, err := profile.NewCPFCipher([profile.KeySize]byte{1})
	if err != nil {
		t.Fatal(err)
	}
	sms := new(panelSMS)
	notice := new(testNotice)
	codes := verification.NewService(postgres.NewVerifications(db), sms, nil, verification.NewHasher([]byte("teste local de SOS")), log)
	router := httpapi.NewRouter(db, codes, session.NewService(postgres.NewSessions(db), log), profile.NewService(postgres.NewProfiles(db), cipher, log), nil, log, httpapi.WithSOS(postgres.Incidents{Pool: db}, notice, log))
	server := httptest.NewServer(router)
	defer server.Close()
	client := server.Client()
	client.Timeout = 5 * time.Second
	token := ""
	call := func(method, path, body string, status int) map[string]any {
		t.Helper()
		req, err := http.NewRequestWithContext(ctx, method, server.URL+"/v1/"+path, strings.NewReader(body))
		if err != nil {
			t.Fatal(err)
		}
		req.Header.Set("Content-Type", "application/json")
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		res, err := client.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		data, err := io.ReadAll(res.Body)
		if err != nil || res.StatusCode != status {
			t.Fatalf("%s %s: %d (esperado %d) %s %v", method, path, res.StatusCode, status, data, err)
		}
		if strings.HasPrefix(path, "sos") && res.Header.Get("Cache-Control") != "no-store" {
			t.Fatal("resposta em cache")
		}
		var result map[string]any
		if status != 204 && json.Unmarshal(data, &result) != nil {
			t.Fatal("resposta inválida")
		}
		return result
	}
	login := func(phone string) string {
		start := call("POST", "verifications", fmt.Sprintf(`{"purpose":"app_login","channel":"sms","destination":"%s"}`, phone), 201)
		result := call("POST", "verifications/"+start["id"].(string)+"/confirmation", fmt.Sprintf(`{"code":"%s"}`, sms.code), 200)
		return result["access_token"].(string)
	}
	call("POST", "sos", "{}", 401)
	token = login("+5511999990001")
	call("POST", "sos", "{}", 400)
	now := time.Now().UTC().Truncate(time.Second)
	open := func(id, position string) string {
		return fmt.Sprintf(`{"id":"%s","recorded_at":"%s","position":%s,"battery_pct":38}`, id, now.Format(time.RFC3339), position)
	}
	if s := call("POST", "sos", open(uuid.NewV7().String(), "null"), 201); s["contact_status"] != "no_contact" {
		t.Fatal(s)
	}
	call("PUT", "me/profile", `{"full_name":"Ana Paula Ribeiro","cpf":"529.982.247-25","emergency_contact":{"name":"Marcos","phone":"(12) 99876-5432"},"travel_mode":"walk"}`, 200)
	id := uuid.NewV7().String()
	path := "sos/" + id
	position := func(at time.Time) string {
		return fmt.Sprintf(`{"lat":-23.3861,"lon":-45.6625,"accuracy_m":8,"recorded_at":"%s"}`, at.Format(time.RFC3339))
	}
	body := open(id, position(now.Add(-time.Minute)))
	created := call("POST", "sos", body, 201)
	if created["id"] != id || created["status"] != "open" || created["contact_status"] != "simulated" || created["received_at"] == nil {
		t.Fatal(created)
	}
	call("POST", "sos", body, 200)
	if notice.calls != 1 || notice.phone != "+5512998765432" || !strings.Contains(notice.text, "maps.google.com/?q=-23.386100,-45.662500") {
		t.Fatal("destino, texto ou contagem incorretos")
	}
	if s := call("GET", path, "", 200); s["received_at"] != created["received_at"] {
		t.Fatal(s)
	}
	update := fmt.Sprintf(`{"position":%s,"battery_pct":24}`, position(now))
	call("PUT", path+"/position", "{}", 422)
	call("PUT", path+"/position", update, 204)
	call("PUT", path+"/position", update, 204)
	var battery int
	if err = db.QueryRow(ctx, "SELECT battery_pct FROM incidents WHERE id=$1", id).Scan(&battery); err != nil || battery != 24 {
		t.Fatal(battery, err)
	}
	failed := open(uuid.NewV7().String(), `{"lat":200}`)
	if s := call("POST", "sos", failed, 201); s["contact_status"] != "failed" {
		t.Fatal(s)
	}
	call("POST", "sos", failed, 200)
	if notice.calls != 2 {
		t.Fatal("aviso repetido")
	}
	if _, err = db.Exec(ctx, "UPDATE incidents SET status='closed',closed_at=now() WHERE id=$1", id); err != nil {
		t.Fatal(err)
	}
	call("PUT", path+"/position", update, 409)
	if s := call("POST", "sos", body, 200); s["status"] != "closed" {
		t.Fatal(s)
	}
	token = login("+5511999990002")
	call("GET", path, "", 404)
	call("PUT", path+"/position", update, 404)
	call("POST", "sos", body, 404)
	server.Close()
	for _, private := range []string{"-23.3861", "-45.6625", "5512998765432", "Ana Paula", "maps.google.com", token} {
		if strings.Contains(logs.String(), private) {
			t.Fatal("dado pessoal no log")
		}
	}
}
