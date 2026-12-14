package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/emergency"
	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

const (
	noticeOrigin  = "https://painel.example.org"
	panelNotices  = "/v1/panel/notices"
	publicNotices = "/v1/route/notices"
)

func importNoticeRoute(t *testing.T, routes *postgres.Routes) {
	t.Helper()
	dir := "../../data/rota-provisoria"
	data, err := os.ReadFile(filepath.Join(dir, "rota.json"))
	if err != nil {
		t.Fatal(err)
	}
	m, err := route.ParseManifest(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	gpx, err := os.ReadFile(filepath.Join(dir, m.GPXFile))
	if err != nil {
		t.Fatal(err)
	}
	line, err := route.ParseGPX(bytes.NewReader(gpx))
	if err != nil {
		t.Fatal(err)
	}
	_, err = routes.Import(t.Context(), route.Import{Manifest: m, Line: line, SourceFile: m.GPXFile, SourceSHA256: fmt.Sprintf("%x", sha256.Sum256(gpx))})
	if err != nil {
		t.Fatal(err)
	}
}

func TestNoticeHTTP(t *testing.T) {
	ctx := t.Context()
	db, err := postgres.Connect(ctx, testSchemaURL(t))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	var logs bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&logs, nil))
	if err := postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		t.Fatal(err)
	}
	token := session.NewPanelToken()
	var expiry time.Time
	err = db.QueryRow(ctx, `WITH staff AS (
		INSERT INTO panel_users (id,name,email,phone,password_hash)
		VALUES(gen_random_uuid(),'Equipe de teste','teste@example.org','+5512991234567','teste') RETURNING id)
		INSERT INTO sessions(id,audience,panel_user_id,token_hash,token_expires_at,expires_at,ip,user_agent)
		SELECT gen_random_uuid(),'panel',id,$1,now()+interval '12 hours',now()+interval '12 hours','127.0.0.1','teste' FROM staff
		RETURNING now()+interval '1 hour'`, session.Hash(token)).Scan(&expiry)
	if err != nil {
		t.Fatal(err)
	}
	opt, err := httpapi.WithPanel(postgres.Panel{Pool: db}, nil, verification.Hasher{}, noticeOrigin, true, log)
	if err != nil {
		t.Fatal(err)
	}
	routes := postgres.NewRoutes(db)
	router := httpapi.NewRouter(db, nil, nil, nil, nil, log, opt)
	call := func(path, body string, status int) string {
		t.Helper()
		method := "GET"
		if body != "" {
			method = "POST"
		}
		req := httptest.NewRequestWithContext(ctx, method, path, strings.NewReader(body))
		if strings.HasPrefix(path, panelNotices) {
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Origin", noticeOrigin)
			req.AddCookie(&http.Cookie{Name: "__Host-rdl_session", Value: token})
		}
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		if w.Code != status || w.Header().Get("Cache-Control") != "no-store" || w.Header().Get("Set-Cookie") != "" {
			t.Fatalf("%s: esperado %d sem cache ou troca de sessão, veio %d: %s", path, status, w.Code, w.Body.String())
		}
		return w.Body.String()
	}
	call(publicNotices, "", 404)
	call(panelNotices, "", 404)
	importNoticeRoute(t, routes)
	// Monta outra vez depois da escrita: o cache de versão não pode esconder
	// nenhuma mudança indevida no conteúdo (inclusive nas notas das etapas).
	etag := func() string {
		t.Helper()
		pkg, err := route.NewPackages(routes, route.MainSlug, emergency.Content{}, nil, log).Current(ctx)
		if err != nil {
			t.Fatal(err)
		}
		return pkg.ETag
	}
	before := etag()
	empty := call(publicNotices, "", 200)
	if !strings.Contains(empty, `"notices":[]`) {
		t.Fatal("sem avisos", empty)
	}
	id := uuid.NewV4().String()
	local := expiry.In(time.FixedZone("Brasília", -3*3600)).Format(time.RFC3339Nano)
	body := fmt.Sprintf(`{"id":"%s","route_version":1,"kind":"weather","stages":[6,5],
		"title":" Chuva forte ","message":" Procure abrigo. ","expires_at":"%s"}`, id, local)
	closePath := panelNotices + "/" + id + "/close"
	call(closePath, "{}", 404)
	call(panelNotices, strings.Replace(body, "[6,5]", "[6,8]", 1), 422)
	call(panelNotices, strings.Replace(body, "version\":1", "version\":2", 1), 409)
	// Simula falha na gravação. O erro não deve vazar o conteúdo nem
	// encerrar a sessão, e a repetição do pedido ainda deve criar o aviso.
	if _, err := db.Exec(ctx, "ALTER TABLE stage_notices ADD CONSTRAINT reject_test CHECK (false)"); err != nil {
		t.Fatal(err)
	}
	if failure := call(panelNotices, body, 500); strings.Contains(failure, "Procure abrigo") {
		t.Fatal("mensagem pública na resposta de erro")
	}
	if _, err := db.Exec(ctx, "ALTER TABLE stage_notices DROP CONSTRAINT reject_test"); err != nil {
		t.Fatal(err)
	}
	for _, code := range []int{201, 200} {
		var ack map[string]any
		if json.Unmarshal([]byte(call(panelNotices, body, code)), &ack) != nil || len(ack) != 2 || ack["id"] != id || ack["active"] != true {
			t.Fatal("publicação", ack)
		}
	}
	call(panelNotices, strings.Replace(body, "Chuva", "Sol", 1), 409)
	public := call(publicNotices, "", 200)
	if public != call(panelNotices, "", 200) || etag() != before {
		t.Fatal("projeções diferentes ou pacote modificado")
	}
	checkPublicNotice(t, public, id, expiry)
	call(closePath, `{"extra":true}`, 400)
	for range 2 {
		call(closePath, "{}", 204)
	}
	if !strings.Contains(call(panelNotices, body, 200), `"active":false`) || call(publicNotices, "", 200) != empty || etag() != before {
		t.Fatal("encerramento não foi definitivo ou modificou o pacote")
	}
	if strings.Contains(logs.String(), "Procure abrigo") || strings.Contains(logs.String(), "Chuva forte") || strings.Contains(logs.String(), token) {
		t.Fatal("texto ou token no log")
	}
}

func checkPublicNotice(t *testing.T, public, id string, expiry time.Time) {
	t.Helper()
	var list struct {
		Version int `json:"route_version"`
		Stages  []struct {
			Number int    `json:"number"`
			Start  string `json:"start_town"`
			End    string `json:"end_town"`
		} `json:"stages"`
		Notices []struct {
			ID, Kind, Title, Message string
			Stages                   []int
			Published                time.Time `json:"published_at"`
			Expires                  time.Time `json:"expires_at"`
		} `json:"notices"`
	}
	decoder := json.NewDecoder(strings.NewReader(public))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&list); err != nil || list.Version != 1 || len(list.Stages) != 7 || len(list.Notices) != 1 {
		t.Fatal("projeção pública", err, public)
	}
	for i, stage := range list.Stages {
		if stage.Number != i+1 || stage.Start == "" || stage.End == "" {
			t.Fatal("etapa inválida", stage)
		}
	}
	n := list.Notices[0]
	if n.ID != id || n.Title != "Chuva forte" || n.Message != "Procure abrigo." || n.Kind != "weather" ||
		len(n.Stages) != 2 || n.Stages[0] != 5 || n.Stages[1] != 6 || !n.Expires.Equal(expiry) ||
		n.Published.IsZero() || !n.Published.Before(n.Expires) || n.Published.Location() != time.UTC || n.Expires.Location() != time.UTC {
		t.Fatalf("projeção do aviso: %+v", n)
	}
}
