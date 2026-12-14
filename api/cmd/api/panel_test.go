package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"regexp"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

type panelSMS struct{ code string }

func (s *panelSMS) Send(_ context.Context, _ string, text string) error {
	s.code = regexp.MustCompile("[0-9]{6}").FindString(text)
	return nil
}

func TestPanelSignIn(t *testing.T) {
	ctx := t.Context()
	db, err := postgres.Connect(ctx, testSchemaURL(t))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	log := slog.Default()
	if err = postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		t.Fatal(err)
	}
	store := postgres.Panel{Pool: db}
	const email = "equipe@example.org"
	const origin = "https://painel.example.org"
	if err = store.ManageUser(ctx, "create", email, "Ana", "+5512991234567", "muito curta"); err == nil {
		t.Fatal("senha curta")
	}
	if err = store.ManageUser(ctx, "create", email, "Ana", "+5512991234567", "uma frase de teste"); err != nil {
		t.Fatal(err)
	}
	sender := new(panelSMS)
	hasher := verification.NewHasher([]byte("segredo para teste"))
	codes := verification.NewService(postgres.NewVerifications(db), sender, nil, hasher, log)
	opt, err := httpapi.WithPanel(store, codes, hasher, origin, true, log)
	if err != nil {
		t.Fatal(err)
	}
	router := httpapi.NewRouter(db, codes, nil, nil, nil, log, opt)
	var cookie *http.Cookie
	call := func(path, body, site string, status int) *httptest.ResponseRecorder {
		t.Helper()
		method := "POST"
		if body == "" {
			method = "GET"
		}
		r := httptest.NewRequest(method, "/v1/"+path, strings.NewReader(body))
		r.Header.Set("Origin", site)
		r.Header.Set("Content-Type", "application/json")
		if cookie != nil {
			r.AddCookie(cookie)
		}
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		if w.Code != status {
			t.Fatalf("%s: %d %s", path, w.Code, w.Body.String())
		}
		if status == 403 && !strings.Contains(w.Body.String(), "forbidden_origin") {
			t.Fatal(w.Body.String())
		}
		return w
	}
	const login = `{"email":"Equipe@example.org","password":"uma frase de teste"}`
	call("panel/me", "", origin, 401)
	call("panel/incidents?active=true", "", origin, 401)
	call("panel/login", login, "", 403)
	call("panel/login", login, "https://outro.example.org", 403)
	challenge := call("panel/login", login, origin, 200)
	var data map[string]string
	if err = json.NewDecoder(challenge.Body).Decode(&data); err != nil {
		t.Fatal(err)
	}
	id := data["verification_id"]
	confirm := fmt.Sprintf(`{"verification_id":"%s","code":"%s"}`, id, sender.code)
	call("verifications/"+id+"/confirmation", confirm, origin, 404)
	wrong := "000000"
	if wrong == sender.code {
		wrong = "111111"
	}
	call("panel/login/confirmation", strings.Replace(confirm, sender.code, wrong, 1), origin, 422)
	res := call("panel/login/confirmation", confirm, origin, 200)
	response := res.Result()
	defer response.Body.Close()
	cookie = response.Cookies()[0]
	if cookie.Name != "__Host-rdl_session" || !cookie.Secure || !cookie.HttpOnly || cookie.SameSite != http.SameSiteStrictMode || cookie.Path != "/" || cookie.Domain != "" || cookie.MaxAge != 0 {
		t.Fatal("atributos do cookie")
	}
	call("panel/login/confirmation", confirm, origin, 410)
	call("panel/me", "", origin, 200)
	for _, path := range []string{"overview", "points", "reviews", "pilgrims?q=ana"} {
		call("panel/"+path, "", origin, 200)
	}
	var account uuid.UUID
	if err = db.QueryRow(ctx, "INSERT INTO accounts(id,email,profile_complete) VALUES(gen_random_uuid(),'sos@example.org',true) RETURNING id").Scan(&account); err != nil {
		t.Fatal(err)
	}
	alertID := uuid.NewV7()
	walkID := uuid.NewV7()
	if _, err = db.Exec(ctx, `INSERT INTO routes(slug,name,geog,length_m,off_route_m,provisional,source_file,source_sha256)
 VALUES ('rota-da-luz','Teste',ST_GeogFromText('LINESTRING Z(0 0 1,0 0.01 2)'),1100,80,false,'teste.gpx',repeat('a',64))`); err != nil {
		t.Fatal(err)
	}
	if _, _, _, err = (postgres.Incidents{Pool: db}).Open(ctx, account, alertID, time.Now(), incident.Reading{WalkID: &walkID}); err != nil {
		t.Fatal(err)
	}
	if _, err = db.Exec(ctx, "UPDATE sessions SET last_used_at=now()-interval '7 hours' WHERE audience='panel'"); err != nil {
		t.Fatal(err)
	}
	if _, err = db.Exec(ctx, `INSERT INTO walk_positions(account_id,walk_id,recorded_at,received_at,position,accuracy_m)
 VALUES($1,$2,now()-interval '2 minutes',now(),ST_GeogFromText('POINT(0.015 0.005)'),8)`, account, walkID); err != nil {
		t.Fatal(err)
	}
	detail := "panel/incidents/" + alertID.String()
	alerts := call("panel/incidents?active=true", "", origin, 200)
	if alerts.Header().Get("Cache-Control") != "no-store" || !strings.Contains(alerts.Body.String(), alertID.String()) {
		t.Fatal("lista de ocorrências incorreta")
	}
	call("panel/incidents/invalido", "", origin, 400)
	if !strings.Contains(call(detail, "", origin, 200).Body.String(), `"walk_position":null`) {
		t.Fatal("caminhada visível antes do aceite")
	}
	var idle bool
	if err = db.QueryRow(ctx, "SELECT last_used_at<now()-interval '6 hours' FROM sessions WHERE audience='panel'").Scan(&idle); err != nil || !idle {
		t.Fatal("consulta automática renovou a sessão", err)
	}
	call(detail+"/acknowledge", "{}", "", 403)
	call(detail+"/close", `{"reason":"Antes do aceite"}`, origin, 409)
	call(detail+"/acknowledge", "{}", origin, 204)
	after := call(detail, "", origin, 200)
	if after.Header().Get("Cache-Control") != "no-store" || !strings.Contains(after.Body.String(), `"walk_position":{`) || strings.Contains(after.Body.String(), walkID.String()) {
		t.Fatal("vínculo ou leitura do responsável")
	}
	call(detail+"/acknowledge", "{}", origin, 409)
	call(detail+"/close", `{"reason":"   "}`, origin, 422)
	call(detail+"/close", `{"reason":"Atendimento concluído"}`, origin, 204)
	call(detail, "", origin, 404)
	call("panel/logout", "{}", "", 403)
	call("panel/logout", "{}", origin, 204)
	call("panel/me", "", origin, 401)
	if err = store.ManageUser(ctx, "disable", email, "", "", ""); err != nil {
		t.Fatal(err)
	}
	for range 5 {
		call("panel/login", login, origin, 401)
	}
	call("panel/login", login, origin, 429)
}
