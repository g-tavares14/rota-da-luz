package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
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
			router := NewRouter(c.db, nil, nil, nil, nil, discardLog)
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
	router := NewRouter(fakeDB{}, nil, nil, nil, nil, discardLog)
	rec := httptest.NewRecorder()

	router.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/health", nil))

	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, esperado %d", rec.Code, http.StatusMethodNotAllowed)
	}
}

func TestServerHasTimeouts(t *testing.T) {
	server := newServer(":0", http.NotFoundHandler(), discardLog)

	if server.ReadHeaderTimeout <= 0 || server.ReadTimeout <= 0 || server.WriteTimeout <= 0 || server.IdleTimeout <= 0 {
		t.Errorf("prazos = header %v, leitura %v, escrita %v, ocioso %v; todos precisam ser maiores que zero",
			server.ReadHeaderTimeout, server.ReadTimeout, server.WriteTimeout, server.IdleTimeout)
	}
	if server.MaxHeaderBytes != maxHeaderBytes {
		t.Errorf("MaxHeaderBytes = %d, esperado %d", server.MaxHeaderBytes, maxHeaderBytes)
	}
}

// TestServerDropsSlowBody confere que um corpo mandado aos pouquinhos não
// segura a conexão além do prazo de leitura.
func TestServerDropsSlowBody(t *testing.T) {
	server := newServer("", http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
		_, _ = io.Copy(io.Discard, r.Body)
	}), discardLog)
	server.ReadTimeout = 200 * time.Millisecond

	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	go func() { _ = server.Serve(listener) }()
	t.Cleanup(func() { _ = server.Close() })

	conn, err := net.Dial("tcp", listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	_, _ = io.WriteString(conn, "POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 1000\r\n\r\na")

	// O servidor fecha a conexão sozinho; sem ReadTimeout, a leitura abaixo
	// só voltaria pelo prazo do teste.
	_ = conn.SetReadDeadline(time.Now().Add(5 * time.Second))
	start := time.Now()
	_, _ = io.Copy(io.Discard, conn)
	if waited := time.Since(start); waited > 2*time.Second {
		t.Errorf("a conexão ficou aberta %v com o corpo pela metade", waited)
	}
}
