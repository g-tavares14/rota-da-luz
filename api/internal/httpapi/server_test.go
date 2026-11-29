package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"
)

// fakeDB cumpre DBChecker sem precisar de um PostgreSQL de verdade.
type fakeDB struct {
	err error
}

func (f fakeDB) Ping(context.Context) error { return f.err }

// discardLog descarta os logs para não poluir a saída dos testes.
var discardLog = slog.New(slog.NewTextHandler(io.Discard, nil))

func TestHealth(t *testing.T) {
	cases := []struct {
		name       string
		db         fakeDB
		wantStatus int
		wantBody   healthResponse
	}{
		{
			name:       "database up",
			db:         fakeDB{},
			wantStatus: http.StatusOK,
			wantBody:   healthResponse{Status: "ok", Database: "ok"},
		},
		{
			name:       "database down",
			db:         fakeDB{err: errors.New("connection refused")},
			wantStatus: http.StatusServiceUnavailable,
			wantBody:   healthResponse{Status: "error", Database: "error"},
		},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			router := NewRouter(c.db, nil, nil, nil, discardLog)
			rec := httptest.NewRecorder()

			router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/health", nil))

			if rec.Code != c.wantStatus {
				t.Errorf("status = %d, esperado %d", rec.Code, c.wantStatus)
			}
			if ct := rec.Header().Get("Content-Type"); ct != "application/json; charset=utf-8" {
				t.Errorf("Content-Type = %q", ct)
			}
			var body healthResponse
			if err := json.NewDecoder(rec.Body).Decode(&body); err != nil {
				t.Fatalf("corpo não é JSON: %v", err)
			}
			if body != c.wantBody {
				t.Errorf("corpo = %+v, esperado %+v", body, c.wantBody)
			}
		})
	}
}

func TestHealthOnlyAcceptsGET(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, nil, nil, discardLog)
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/health", nil))

	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, esperado %d", rec.Code, http.StatusMethodNotAllowed)
	}
}
