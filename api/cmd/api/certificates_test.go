package main

import (
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

func TestCertificateHTTP(t *testing.T) {
	ctx := t.Context()
	db, err := postgres.Connect(ctx, testSchemaURL(t))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	logs := new(strings.Builder)
	log := slog.New(slog.NewJSONHandler(logs, nil))
	if err := postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		t.Fatal(err)
	}
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := db.Exec(ctx, q, args...); err != nil {
			t.Fatal(err)
		}
	}
	owner, staff, event := uuid.NewV7(), uuid.NewV4(), uuid.NewV7()
	start, tokens := session.NewAppSession(netip.MustParseAddr("127.0.0.1"), "", session.DefaultAppPolicy)
	panelToken := session.NewPanelToken()
	exec(`INSERT INTO accounts(id,email,profile_complete) VALUES($1,'dona@example.invalid',true)`, owner)
	exec(`INSERT INTO profiles(account_id,full_name,cpf_encrypted,cpf_masked,emergency_name,emergency_phone,travel_mode)
 VALUES($1,'Titular de exemplo',repeat('X',40)::bytea,'•••.123.456-••','Contato de teste','+5512991234567','walk')`, owner)
	exec(`INSERT INTO panel_users(id,name,email,phone,password_hash) VALUES($1,'Equipe','equipe@example.invalid','+5512991234567','teste')`, staff)
	exec(`INSERT INTO sessions(id,audience,account_id,token_hash,refresh_hash,token_expires_at,expires_at,ip)
 VALUES($1,'app',$2,$3,$4,now()+interval '10 minutes',now()+interval '1 hour','127.0.0.1')`, start.ID, owner, start.AccessHash, start.RefreshHash)
	exec(`INSERT INTO sessions(id,audience,panel_user_id,token_hash,token_expires_at,expires_at,ip)
 VALUES($1,'panel',$2,$3,now()+interval '10 minutes',now()+interval '1 hour','127.0.0.1')`, uuid.NewV4(), staff, session.Hash(panelToken))
	const origin = "http://localhost:5173"
	panel, err := httpapi.WithPanel(postgres.Panel{Pool: db}, nil, verification.Hasher{}, origin, false, log)
	if err != nil {
		t.Fatal(err)
	}
	certs := postgres.NewCertificates(db, "Ensaio", "https://teste.invalid", "../../../app/assets/fontes")
	sessions := session.NewService(postgres.NewSessions(db), log)
	router := httpapi.NewRouter(db, nil, sessions, nil, nil, log, panel, httpapi.WithStamps(postgres.Stamps{Pool: db}, nil))
	auth := true
	site := origin
	call := func(path, body string, want int) string {
		t.Helper()
		method := "GET"
		if body != "" {
			method = "POST"
		}
		r := httptest.NewRequest(method, "/v1/"+path, strings.NewReader(body))
		r.Header.Set("Origin", site)
		r.Header.Set("Content-Type", "application/json")
		if auth {
			r.Header.Set("Authorization", "Bearer "+tokens.Access)
			r.AddCookie(&http.Cookie{Name: "rdl_session", Value: panelToken})
		}
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		if w.Code != want {
			t.Fatalf("%s: %d em vez de %d: %s", path, w.Code, want, w.Body.String())
		}
		return w.Body.String()
	}
	const list = "panel/certificates"
	mine := "certificates/" + event.String()
	batch := fmt.Sprintf(`{"items":[{"id":"%s","type":"certificate_request","recorded_at":"%s","data":{"route":"rota-da-luz","version":1}}]}`, event, time.Now().UTC().Format(time.RFC3339))
	check := func(path, body, status string) {
		t.Helper()
		if !strings.Contains(call(path, body, 200), `"status":"`+status+`"`) {
			t.Fatal(path, status)
		}
	}
	call(list, "", 404)
	call(mine, "", 404)
	check("outbox", batch, "rejected")
	router = httpapi.NewRouter(db, nil, sessions, nil, nil, log, panel, httpapi.WithStamps(postgres.Stamps{Pool: db, Certificates: certs}, nil), httpapi.WithCertificates(certs))
	auth = false
	call(list, "", 401)
	call(mine, "", 401)
	call("outbox", batch, 401)
	auth = true
	check("stamps", batch, "rejected")
	check("outbox", strings.Replace(batch, `"version":1`, `"version":1,"name":"Teste"`, 1), "rejected")
	check("outbox", strings.Replace(batch, "rota-da-luz", "outra", 1), "rejected")
	check("outbox", batch, "accepted")
	check("outbox", batch, "duplicate")
	check(mine, "", "in_review")
	call("certificates/invalido", "", 404)
	call("certificates/"+uuid.NewV7().String(), "", 404)
	call(list, "", 403)
	exec("UPDATE panel_users SET certificate_reviewer=true")
	var queue struct{ Items []postgres.CertificateReview }
	body := call(list, "", 200)
	if err := json.Unmarshal([]byte(body), &queue); err != nil || len(queue.Items) != 1 || strings.Contains(body, "Contato de teste") || strings.Contains(body, "+5512") || strings.Contains(body, "123.456") {
		t.Fatal(body, err)
	}
	decision := list + "/" + queue.Items[0].ID + "/decision"
	const reject = `{"decision":"rejected","reason":"Faltam passagens"}`
	site = ""
	call(decision, reject, 403)
	site = origin
	call(list+"/x/decision", reject, 404)
	call(decision, `{}`, 422)
	call(decision, `{"decision":"approved","reason":"    "}`, 422)
	call(decision, `{"decision":"approved","reason":"teste"}`, 409)
	exec("UPDATE panel_users SET certificate_reviewer=false")
	call(decision, reject, 403)
	exec("UPDATE panel_users SET certificate_reviewer=true")
	call(decision, reject, 204)
	call(decision, reject, 409)
	check(mine, "", "rejected")
	exec("UPDATE sessions SET expires_at=now()-interval '1 hour'")
	call(list, "", 401)
	call(mine, "", 401)
	for _, private := range []string{"Titular de exemplo", event.String(), tokens.Access, panelToken, "Faltam passagens"} {
		if strings.Contains(logs.String(), private) {
			t.Fatal("campo privado no log")
		}
	}
}
