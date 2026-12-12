package httpapi

import (
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

func deleteSession(t *testing.T, sessions AppSessions, authorization string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, nil, sessions, nil, nil, discardLog)
	req := httptest.NewRequest(http.MethodDelete, "/v1/sessions/current", nil)
	if authorization != "" {
		req.Header.Set("Authorization", authorization)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestLogoutOK(t *testing.T) {
	current := session.Current{ID: uuid.NewV4(), Account: session.Account{ID: uuid.NewV4()}}
	sessions := &fakeSessions{current: current}

	rec := deleteSession(t, sessions, "Bearer "+testTokens(t).Access)
	if rec.Code != http.StatusNoContent {
		t.Fatalf("status = %d, esperado 204; corpo: %s", rec.Code, rec.Body)
	}
	if rec.Body.Len() != 0 {
		t.Errorf("corpo = %q, esperado vazio", rec.Body)
	}
	if sessions.logoutCalls != 1 || sessions.gotLogout != current {
		t.Errorf("encerrou %+v (%d vezes), esperado a sessão dona do token", sessions.gotLogout, sessions.logoutCalls)
	}
}

func TestLogoutUnauthorized(t *testing.T) {
	tokens := testTokens(t)
	for _, tc := range []struct {
		name          string
		authorization string
		err           error
	}{
		{"sem cabeçalho", "", nil},
		{"token de renovação", "Bearer " + tokens.Refresh, nil},
		// Sair de novo com o token de uma sessão já encerrada.
		{"sessão não encontrada", "Bearer " + tokens.Access, session.ErrNotFound},
	} {
		t.Run(tc.name, func(t *testing.T) {
			sessions := &fakeSessions{err: tc.err}
			rec := deleteSession(t, sessions, tc.authorization)
			if rec.Code != http.StatusUnauthorized {
				t.Fatalf("status = %d, esperado 401; corpo: %s", rec.Code, rec.Body)
			}
			if body := decode[errorResponse](t, rec); body.Error != "unauthorized" {
				t.Errorf("error = %q, esperado unauthorized", body.Error)
			}
			if sessions.logoutCalls != 0 {
				t.Error("encerrou uma sessão sem token válido")
			}
		})
	}
}

func TestLogoutDatabaseError(t *testing.T) {
	sessions := &fakeSessions{logoutErr: errors.New("banco fora")}
	rec := deleteSession(t, sessions, "Bearer "+testTokens(t).Access)
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, esperado 500; corpo: %s", rec.Code, rec.Body)
	}
	if body := decode[errorResponse](t, rec); body.Error != "internal_error" {
		t.Errorf("error = %q, esperado internal_error", body.Error)
	}
}

func TestLogoutOnlyAcceptsDELETE(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, &fakeSessions{}, nil, nil, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/sessions/current", nil)
	req.Header.Set("Authorization", "Bearer "+testTokens(t).Access)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, esperado 405", rec.Code)
	}
}
