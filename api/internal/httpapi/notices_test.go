package httpapi

import (
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

func TestNoticePanelAuthorization(t *testing.T) {
	const panel, origin, media = "/v1/panel/notices", "https://painel.example.org", "application/json"
	log := slog.New(slog.DiscardHandler)
	opt, err := WithPanel(postgres.Panel{}, nil, verification.Hasher{}, origin, true, log)
	if err != nil {
		t.Fatal(err)
	}
	router := NewRouter(nil, nil, nil, nil, nil, log, opt)
	_, app := session.NewAppSession(netip.IPv4Unspecified(), "teste", session.Policy{})
	check := func(method, path, site, content string, status int) {
		t.Helper()
		r := httptest.NewRequest(method, path, strings.NewReader("{}"))
		r.Header.Set("Content-Type", content)
		r.Header.Set("Origin", site)
		r.Header.Set("Authorization", "Bearer "+app.Access)
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		if w.Code != status || w.Header().Get("Cache-Control") != "no-store" {
			t.Fatalf("%s %s: %d, esperado %d sem cache", method, path, w.Code, status)
		}
	}
	check("GET", panel, origin, media, 401)
	for _, path := range []string{panel, panel + "/" + uuid.NewV4().String() + "/close"} {
		check("POST", path, origin, media, 401)
		check("POST", path, "", media, 403)
		check("POST", path, "https://outro.example.org", media, 403)
		check("POST", path, origin, "text/plain", 415)
	}
}

func TestNoticeRequestBody(t *testing.T) {
	n := noticeAPI{log: slog.New(slog.DiscardHandler)}
	call := func(handler protectedPanel, body string, status int) {
		t.Helper()
		r := httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body))
		r.SetPathValue("id", uuid.NewV4().String())
		w := httptest.NewRecorder()
		handler(w, r, postgres.PanelUser{})
		if w.Code != status {
			t.Fatalf("corpo: %d, esperado %d", w.Code, status)
		}
	}
	for _, body := range []string{`null`, `{} {}`, `[]`, `{"extra":true}`, `{"ID":1}`,
		`{"title":"a","title":"b"}`, `{"title":123}`, `{"id":`, "{}" + strings.Repeat(" ", maxRequestBody)} {
		call(n.publish, body, 400)
		call(n.close, body, 400)
	}
	call(n.publish, `{}`, 422)
	for _, bad := range []string{"2027-01-01T10:00:00", "2027-01-01T10:00:00+00:60", "2027-02-31T10:00:00Z"} {
		call(n.publish, `{"id":"`+uuid.NewV4().String()+`","expires_at":"`+bad+`"}`, 422)
	}
}
