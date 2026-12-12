package httpapi

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

func postRefresh(t *testing.T, sessions AppSessions, body, contentType string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, nil, sessions, nil, nil, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/sessions/refresh", strings.NewReader(body))
	req.Header.Set("Content-Type", contentType)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestRefreshSessionOK(t *testing.T) {
	now := time.Date(2027, 3, 10, 10, 1, 0, 0, time.FixedZone("BRT", -3*3600))
	accountID := uuid.MustParse("5f1c2a3b-4c5d-4e6f-8a9b-0c1d2e3f4a5b")
	sessions := &fakeSessions{issued: session.Issued{
		Tokens:  session.Tokens{Access: "rdl_at_novo", Refresh: "rdl_rt_novo"},
		Expiry:  session.Expiry{AccessExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(90 * 24 * time.Hour)},
		Account: session.Account{ID: accountID, ProfileComplete: true},
	}}

	rec := postRefresh(t, sessions, `{"refresh_token":"rdl_rt_atual"}`, "application/json")
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, esperado 200; corpo: %s", rec.Code, rec.Body)
	}
	if sessions.gotRefresh != "rdl_rt_atual" {
		t.Errorf("token repassado = %q, esperado rdl_rt_atual", sessions.gotRefresh)
	}
	if got := rec.Header().Get("Cache-Control"); got != "no-store" {
		t.Errorf("Cache-Control = %q, esperado no-store", got)
	}

	body := decode[map[string]any](t, rec)
	want := map[string]any{
		"access_token":       "rdl_at_novo",
		"access_expires_at":  "2027-03-10T14:01:00Z",
		"refresh_token":      "rdl_rt_novo",
		"refresh_expires_at": "2027-06-08T13:01:00Z",
	}
	for k, v := range want {
		if body[k] != v {
			t.Errorf("%s = %v, esperado %v", k, body[k], v)
		}
	}
	account, _ := body["account"].(map[string]any)
	if account["id"] != accountID.String() || account["profile_complete"] != true {
		t.Errorf("account = %v", account)
	}
}

func TestRefreshSessionErrors(t *testing.T) {
	cases := []struct {
		err        error
		wantStatus int
		wantError  string
	}{
		{session.ErrInvalidRefreshToken, http.StatusUnauthorized, "invalid_refresh_token"},
		{session.ErrSessionExpired, http.StatusUnauthorized, "session_expired"},
		{session.ErrSessionRevoked, http.StatusUnauthorized, "session_revoked"},
		// Falha do banco não tira o peregrino da conta.
		{errors.New("banco fora"), http.StatusInternalServerError, "internal_error"},
	}
	for _, tc := range cases {
		t.Run(tc.wantError, func(t *testing.T) {
			rec := postRefresh(t, &fakeSessions{refreshErr: tc.err}, `{"refresh_token":"rdl_rt_x"}`, "application/json")
			if rec.Code != tc.wantStatus {
				t.Fatalf("status = %d, esperado %d", rec.Code, tc.wantStatus)
			}
			body := decode[errorResponse](t, rec)
			if body.Error != tc.wantError {
				t.Errorf("error = %q, esperado %q", body.Error, tc.wantError)
			}
			if tc.wantStatus == http.StatusUnauthorized && body.Message != msgSessionEnded {
				t.Errorf("message = %q, esperado %q", body.Message, msgSessionEnded)
			}
		})
	}
}

func TestRefreshSessionBadRequests(t *testing.T) {
	cases := []struct {
		name, body, contentType string
		wantStatus              int
	}{
		{"sem JSON", `refresh_token=rdl_rt_x`, "application/x-www-form-urlencoded", http.StatusUnsupportedMediaType},
		{"JSON quebrado", `{"refresh_token":`, "application/json", http.StatusBadRequest},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			sessions := &fakeSessions{}
			rec := postRefresh(t, sessions, tc.body, tc.contentType)
			if rec.Code != tc.wantStatus {
				t.Errorf("status = %d, esperado %d", rec.Code, tc.wantStatus)
			}
			if sessions.gotRefresh != "" {
				t.Error("chamou a renovação com um pedido inválido")
			}
		})
	}
}
