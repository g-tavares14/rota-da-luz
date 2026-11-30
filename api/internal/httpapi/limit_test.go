package httpapi

import (
	"net/http"
	"net/http/httptest"
	"testing"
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
