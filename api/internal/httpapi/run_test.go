package httpapi

import (
	"bytes"
	"context"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// freeAddr devolve um endereço local com uma porta livre agora.
func freeAddr(t *testing.T) string {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	addr := ln.Addr().String()
	_ = ln.Close()
	return addr
}

// startRun sobe o Run numa goroutine e espera a porta responder.
func startRun(ctx context.Context, t *testing.T, addr string, handler http.Handler) <-chan error {
	t.Helper()
	done := make(chan error, 1)
	go func() { done <- Run(ctx, addr, handler, discardLog) }()

	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		conn, err := net.Dial("tcp", addr)
		if err == nil {
			_ = conn.Close()
			return done
		}
		select {
		case err := <-done:
			t.Fatalf("Run parou antes de subir: %v", err)
		case <-time.After(10 * time.Millisecond):
		}
	}
	t.Fatal("o servidor não subiu a tempo")
	return nil
}

func waitRun(t *testing.T, done <-chan error) error {
	t.Helper()
	select {
	case err := <-done:
		return err
	case <-time.After(5 * time.Second):
		t.Fatal("Run não voltou depois do cancelamento")
		return nil
	}
}

func TestRunServesUntilCanceled(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	addr := freeAddr(t)
	done := startRun(ctx, t, addr, NewRouter(fakeDB{}, nil, nil, nil, nil, discardLog))

	resp, err := http.Get("http://" + addr + "/health")
	if err != nil {
		t.Fatalf("GET /health: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Errorf("status = %d", resp.StatusCode)
	}

	cancel()
	if err := waitRun(t, done); err != nil {
		t.Errorf("Run devolveu %v, esperado nil num desligamento normal", err)
	}
	if conn, err := net.Dial("tcp", addr); err == nil {
		_ = conn.Close()
		t.Error("a porta continua aberta depois do desligamento")
	}
}

func TestRunWaitsForRequestsInFlight(t *testing.T) {
	started := make(chan struct{})
	release := make(chan struct{})
	slow := http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		close(started)
		<-release
		w.WriteHeader(http.StatusNoContent)
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	addr := freeAddr(t)
	done := startRun(ctx, t, addr, slow)

	status := make(chan int, 1)
	go func() {
		resp, err := http.Get("http://" + addr + "/")
		if err != nil {
			status <- 0
			return
		}
		_ = resp.Body.Close()
		status <- resp.StatusCode
	}()

	<-started
	cancel()
	// O pedido em andamento ainda não terminou: o Run tem de esperar.
	select {
	case err := <-done:
		t.Fatalf("Run voltou (%v) com um pedido em andamento", err)
	case <-time.After(100 * time.Millisecond):
	}

	close(release)
	if got := <-status; got != http.StatusNoContent {
		t.Errorf("o pedido em andamento terminou com %d, esperado 204", got)
	}
	if err := waitRun(t, done); err != nil {
		t.Errorf("Run devolveu %v", err)
	}
}

func TestRunPortInUse(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer ln.Close()

	done := make(chan error, 1)
	go func() { done <- Run(context.Background(), ln.Addr().String(), http.NotFoundHandler(), discardLog) }()
	select {
	case err := <-done:
		if err == nil {
			t.Error("esperava erro com a porta ocupada")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("Run não devolveu o erro da porta ocupada")
	}
}

func TestWriteJSONLogsEncodeError(t *testing.T) {
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))
	rec := httptest.NewRecorder()

	// Um canal não vira JSON.
	writeJSON(rec, log, http.StatusOK, map[string]any{"x": make(chan int)})

	if rec.Code != http.StatusOK {
		t.Errorf("status = %d", rec.Code)
	}
	if !strings.Contains(buf.String(), "falha ao escrever a resposta JSON") {
		t.Errorf("o erro não foi para o log: %q", buf.String())
	}
}

func TestStatusRecorderDefaultsToOKAndUnwraps(t *testing.T) {
	inner := httptest.NewRecorder()
	rec := &statusRecorder{ResponseWriter: inner}

	if _, err := rec.Write([]byte("oi")); err != nil {
		t.Fatal(err)
	}
	if rec.status != http.StatusOK {
		t.Errorf("status = %d, esperado 200 quando a rota só escreve o corpo", rec.status)
	}
	// O ResponseController chega ao ResponseWriter de verdade pelo Unwrap.
	if err := http.NewResponseController(rec).Flush(); err != nil {
		t.Errorf("Flush pelo ResponseController: %v", err)
	}
	if !inner.Flushed {
		t.Error("o Flush não chegou ao ResponseWriter de baixo")
	}
}
