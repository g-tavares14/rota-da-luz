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
	router := httpapi.NewRouter(db, codes, session.NewService(postgres.NewSessions(db), log), profile.NewService(postgres.NewProfiles(db), cipher, log), nil, log, httpapi.WithSOS(postgres.Incidents{Pool: db}, notice, log), httpapi.WithStamps(postgres.Stamps{Pool: db}, nil))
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
	walk := uuid.NewV7().String()
	end := "walks/" + walk + "/end"
	call("POST", end, "{}", 401)
	call("POST", "outbox", "{}", 401)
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
	if _, err = db.Exec(ctx, `INSERT INTO routes(slug,name,geog,length_m,off_route_m,provisional,source_file,source_sha256)
 VALUES ('rota-da-luz','Teste',ST_GeogFromText('LINESTRING Z(0 0 1,0 0.01 2)'),1100,80,false,'teste.gpx',repeat('a',64))`); err != nil {
		t.Fatal(err)
	}
	item := func() string {
		return fmt.Sprintf(`{"items":[{"id":"%s","type":"position","recorded_at":"%s","data":{"walk_id":"%s","lat":0.005,"lon":0.015,"accuracy_m":8}},{}]}`, uuid.NewV7(), now.Format(time.RFC3339), walk)
	}
	batch := item()
	submit := func(route, input, want string) {
		t.Helper()
		results := call("POST", route, input, 200)["results"].([]any)
		if len(results) != 2 || results[0].(map[string]any)["status"] != want || results[1].(map[string]any)["status"] != "rejected" {
			t.Fatal("resultado da fila", results)
		}
	}
	submit("stamps", batch, "rejected")
	submit("outbox", batch, "accepted")
	submit("outbox", batch, "duplicate")
	body := strings.Replace(open(id, position(now.Add(-time.Minute))), "{", `{"walk_id":"`+walk+`",`, 1)
	created := call("POST", "sos", body, 201)
	if created["id"] != id || created["status"] != "open" || created["contact_status"] != "simulated" || created["received_at"] == nil {
		t.Fatal(created)
	}
	call("POST", "sos", body, 200)
	if strings.Contains(notice.text, walk) || strings.Contains(notice.text, "0.015") || notice.calls != 1 || notice.phone != "+5512998765432" || !strings.Contains(notice.text, "maps.google.com/?q=-23.386100,-45.662500") {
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
	var link string
	if err = db.QueryRow(ctx, "SELECT walk_id::text FROM incidents WHERE id=$1", id).Scan(&link); err != nil || link != walk {
		t.Fatal("vínculo da caminhada", err)
	}
	call("POST", "walks/invalido/end", "{}", 400)
	call("POST", end, "{}", 204)
	call("POST", end, "{}", 204)
	submit("outbox", item(), "rejected")
	failed := strings.Replace(open(uuid.NewV7().String(), `{"lat":200}`), "{", `{"walk_id":123,`, 1)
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
	for _, private := range []string{"-23.3861", "-45.6625", "5512998765432", "Ana Paula", "maps.google.com", token, walk, "accuracy_m"} {
		if strings.Contains(logs.String(), private) {
			t.Fatal("dado pessoal no log")
		}
	}
}
