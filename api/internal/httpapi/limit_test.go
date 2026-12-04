package httpapi

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

func TestLimitInFlightRejectsWhenFull(t *testing.T) {
	started := make(chan struct{}, 1)
	release := make(chan struct{})
	handler := limitInFlight(1, discardLog, http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		select {
		case started <- struct{}{}:
		default:
		}
		<-release
		w.WriteHeader(http.StatusNoContent)
	}))

	first := httptest.NewRecorder()
	done := make(chan struct{})
	go func() {
		handler.ServeHTTP(first, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
		close(done)
	}()
	<-started

	second := httptest.NewRecorder()
	handler.ServeHTTP(second, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if second.Code != http.StatusServiceUnavailable {
		t.Fatalf("status com a vaga ocupada = %d, esperado 503", second.Code)
	}
	if got := second.Header().Get("Retry-After"); got != "5" {
		t.Errorf("Retry-After = %q, esperado 5", got)
	}
	if body := decode[errorResponse](t, second); body.Error != "overloaded" || body.Message != msgOverloaded {
		t.Errorf("corpo = %+v", body)
	}

	close(release)
	<-done
	if first.Code != http.StatusNoContent {
		t.Errorf("o primeiro pedido respondeu %d, esperado 204", first.Code)
	}

	// Com a vaga livre de novo, o próximo passa.
	third := httptest.NewRecorder()
	handler.ServeHTTP(third, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if third.Code != http.StatusNoContent {
		t.Errorf("depois de liberar, status = %d, esperado 204", third.Code)
	}
}

// blockingCodes segura RequestCode até release fechar, para simular lentidão
// no provedor de SMS/SMTP.
type blockingCodes struct {
	started chan struct{}
	release chan struct{}
}

func (b *blockingCodes) RequestCode(_ context.Context, _ verification.Request) (verification.Sent, error) {
	select {
	case b.started <- struct{}{}:
	default:
	}
	<-b.release
	return verification.Sent{}, verification.ErrSendFailed
}

func (b *blockingCodes) ConfirmAppLogin(_ context.Context, _ verification.ConfirmRequest) (session.Issued, error) {
	return session.Issued{}, verification.ErrInvalidCode
}

func TestSendLimitIsolatedAndLogsRealRouteOn503(t *testing.T) {
	codes := &blockingCodes{
		started: make(chan struct{}, 1),
		release: make(chan struct{}),
	}
	var buf bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&buf, nil))
	router := NewRouter(fakeDB{}, codes, &fakeSessions{err: session.ErrNotFound}, nil, nil, log, withLimits(1, 1))

	newCodeReq := func() *http.Request {
		req := httptest.NewRequest(http.MethodPost, "/v1/verifications",
			strings.NewReader(`{"channel":"sms","destination":"12991234567","purpose":"app_login"}`))
		req.Header.Set("Content-Type", "application/json")
		return req
	}

	done := make(chan struct{})
	go func() {
		router.ServeHTTP(httptest.NewRecorder(), newCodeReq())
		close(done)
	}()
	<-codes.started

	// Segundo pedido de código recebe 503 com a rota real e nível WARN no log.
	overloaded := httptest.NewRecorder()
	router.ServeHTTP(overloaded, newCodeReq())
	if overloaded.Code != http.StatusServiceUnavailable {
		t.Fatalf("status do 2º envio = %d, esperado 503", overloaded.Code)
	}

	// Enquanto o envio está cheio, GET /v1/me segue atendendo normalmente.
	meRec := httptest.NewRecorder()
	router.ServeHTTP(meRec, httptest.NewRequest(http.MethodGet, "/v1/me", nil))
	if meRec.Code != http.StatusUnauthorized {
		t.Fatalf("GET /v1/me com envio lotado = %d, esperado 401 (não 503)", meRec.Code)
	}

	close(codes.release)
	<-done

	found503 := false
	for _, raw := range strings.Split(strings.TrimSpace(buf.String()), "\n") {
		if raw == "" {
			continue
		}
		var line map[string]any
		if err := json.Unmarshal([]byte(raw), &line); err != nil {
			t.Fatalf("log inválido: %q", raw)
		}
		if line["status"] == float64(http.StatusServiceUnavailable) && line["route"] == "POST /v1/verifications" && line["level"] == "WARN" {
			found503 = true
		}
	}
	if !found503 {
		t.Errorf("esperado log WARN com status 503 e route POST /v1/verifications; logs:\n%s", buf.String())
	}
}
