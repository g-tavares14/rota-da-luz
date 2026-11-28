package httpapi

import (
	"bytes"
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// fakeSessions cumpre AppSessions e guarda o que recebeu.
type fakeSessions struct {
	current session.Current
	err     error

	calls   int
	gotHash []byte

	issued     session.Issued
	refreshErr error
	gotRefresh string

	logoutErr   error
	logoutCalls int
	gotLogout   session.Current
}

func (f *fakeSessions) Logout(_ context.Context, current session.Current) error {
	f.logoutCalls++
	f.gotLogout = current
	return f.logoutErr
}

func (f *fakeSessions) Refresh(_ context.Context, refreshToken string) (session.Issued, error) {
	f.gotRefresh = refreshToken
	return f.issued, f.refreshErr
}

func (f *fakeSessions) AppSessionByAccessHash(_ context.Context, accessHash []byte) (session.Current, error) {
	f.calls++
	f.gotHash = accessHash
	return f.current, f.err
}

// testTokens são tokens com o formato de verdade.
func testTokens(t *testing.T) session.Tokens {
	t.Helper()
	_, tokens := session.NewAppSession(netip.MustParseAddr("203.0.113.7"), "teste", session.DefaultAppPolicy)
	return tokens
}

func getMe(t *testing.T, sessions AppSessions, authorization string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, nil, sessions, discardLog)
	req := httptest.NewRequest(http.MethodGet, "/v1/me", nil)
	if authorization != "" {
		req.Header.Set("Authorization", authorization)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestMeOK(t *testing.T) {
	tokens := testTokens(t)
	accountID := uuid.MustParse("5f1c2a3b-4c5d-4e6f-8a9b-0c1d2e3f4a5b")
	sessions := &fakeSessions{current: session.Current{
		ID:      uuid.NewV4(),
		Account: session.AccountDetails{ID: accountID, Phone: "+5512991234567", ProfileComplete: true},
	}}

	for _, scheme := range []string{"Bearer", "bearer"} {
		rec := getMe(t, sessions, scheme+" "+tokens.Access)
		if rec.Code != http.StatusOK {
			t.Fatalf("%s: status = %d, esperado 200; corpo: %s", scheme, rec.Code, rec.Body)
		}
		if got := rec.Header().Get("Cache-Control"); got != "no-store" {
			t.Errorf("Cache-Control = %q, esperado no-store", got)
		}
		body := decode[map[string]map[string]any](t, rec)
		want := map[string]any{
			"id":               accountID.String(),
			"phone":            "+5512991234567",
			"email":            nil,
			"profile_complete": true,
		}
		if len(body["account"]) != len(want) {
			t.Errorf("account = %v, esperado %v", body["account"], want)
		}
		for k, v := range want {
			if body["account"][k] != v {
				t.Errorf("account.%s = %v, esperado %v", k, body["account"][k], v)
			}
		}
	}
	if !bytes.Equal(sessions.gotHash, session.Hash(tokens.Access)) {
		t.Error("o banco não recebeu o SHA-256 do token de acesso")
	}
}

func TestMeUnauthorized(t *testing.T) {
	tokens := testTokens(t)
	for _, tc := range []struct {
		name          string
		authorization string
		err           error
		wantLookup    bool
	}{
		{"sem cabeçalho", "", nil, false},
		{"sem esquema", tokens.Access, nil, false},
		{"outro esquema", "Basic " + tokens.Access, nil, false},
		{"esquema sem token", "Bearer ", nil, false},
		{"token de renovação", "Bearer " + tokens.Refresh, nil, false},
		{"token curto", "Bearer rdl_at_abc", nil, false},
		{"fora do base64url", "Bearer " + tokens.Access[:len(tokens.Access)-1] + "+", nil, false},
		{"sessão não encontrada", "Bearer " + tokens.Access, session.ErrNotFound, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			sessions := &fakeSessions{err: tc.err}
			rec := getMe(t, sessions, tc.authorization)
			if rec.Code != http.StatusUnauthorized {
				t.Fatalf("status = %d, esperado 401; corpo: %s", rec.Code, rec.Body)
			}
			if got := rec.Header().Get("WWW-Authenticate"); got != "Bearer" {
				t.Errorf("WWW-Authenticate = %q, esperado Bearer", got)
			}
			body := decode[errorResponse](t, rec)
			if body.Error != "unauthorized" || body.Message != msgUnauthorized {
				t.Errorf("corpo = %+v, esperado unauthorized", body)
			}
			if got := sessions.calls > 0; got != tc.wantLookup {
				t.Errorf("foi ao banco = %v, esperado %v", got, tc.wantLookup)
			}
		})
	}
}

func TestMeDatabaseError(t *testing.T) {
	// O banco fora do ar não pode tirar o peregrino da conta: 500, não 401.
	sessions := &fakeSessions{err: errors.New("conexão recusada")}
	rec := getMe(t, sessions, "Bearer "+testTokens(t).Access)
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, esperado 500; corpo: %s", rec.Code, rec.Body)
	}
	if body := decode[errorResponse](t, rec); body.Error != "internal_error" {
		t.Errorf("error = %q, esperado internal_error", body.Error)
	}
}

func TestMeOnlyAcceptsGET(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, &fakeSessions{}, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/me", nil)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, esperado 405", rec.Code)
	}
}
