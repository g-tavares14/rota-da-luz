package httpapi

import (
	"bytes"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// logLines roda um pedido no roteador e devolve as linhas do registro.
func logLines(t *testing.T, req *http.Request, opts ...Option) []map[string]any {
	t.Helper()
	var buf bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&buf, nil))
	codes := &fakeCodes{err: verification.ErrInvalidCode}
	router := NewRouter(fakeDB{}, codes, &fakeSessions{}, nil, nil, log, opts...)
	router.ServeHTTP(httptest.NewRecorder(), req)

	var lines []map[string]any
	for _, raw := range strings.Split(strings.TrimSpace(buf.String()), "\n") {
		if raw == "" {
			continue
		}
		var line map[string]any
		if err := json.Unmarshal([]byte(raw), &line); err != nil {
			t.Fatalf("linha do registro não é JSON: %q", raw)
		}
		lines = append(lines, line)
	}
	return lines
}

func TestLogRequestsWritesRouteStatusAndNetwork(t *testing.T) {
	const token = "rdl_at_AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	req := httptest.NewRequest(http.MethodPost, "/v1/verifications/0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c/confirmation",
		strings.NewReader(`{"code":"12"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	req.RemoteAddr = "203.0.113.7:51234"

	lines := logLines(t, req)
	if len(lines) != 1 {
		t.Fatalf("linhas = %d, esperado 1: %v", len(lines), lines)
	}
	line := lines[0]
	want := map[string]any{
		"msg":     "pedido",
		"method":  "POST",
		"route":   "POST /v1/verifications/{id}/confirmation",
		"status":  float64(http.StatusUnprocessableEntity),
		"network": "203.0.113.0/24",
	}
	for k, v := range want {
		if line[k] != v {
			t.Errorf("%s = %v, esperado %v", k, line[k], v)
		}
	}
	if _, ok := line["duration_ms"]; !ok {
		t.Error("sem duration_ms")
	}
	// Nada de id, corpo, token ou IP inteiro.
	raw, _ := json.Marshal(line)
	for _, secret := range []string{"0b8e7c1e", `"12"`, token, "203.0.113.7"} {
		if strings.Contains(string(raw), secret) {
			t.Errorf("o registro tem %q: %s", secret, raw)
		}
	}
}

func TestLogRequestsSkipsHealth(t *testing.T) {
	if lines := logLines(t, httptest.NewRequest(http.MethodGet, "/health", nil)); len(lines) != 0 {
		t.Errorf("o /health foi registrado: %v", lines)
	}
}

func TestLogRequestsUnknownRoute(t *testing.T) {
	lines := logLines(t, httptest.NewRequest(http.MethodGet, "/v1/nao-existe/52998224725", nil))
	if len(lines) != 1 || lines[0]["route"] != "sem rota" || lines[0]["status"] != float64(http.StatusNotFound) {
		t.Errorf("linhas = %v", lines)
	}
}

func TestLogRequestsUsesForwardedClient(t *testing.T) {
	req := httptest.NewRequest(http.MethodGet, "/v1/nao-existe", nil)
	req.RemoteAddr = "10.0.0.5:51234"
	req.Header.Set("X-Forwarded-For", "198.51.100.9")

	lines := logLines(t, req, WithTrustedProxies([]netip.Prefix{netip.MustParsePrefix("10.0.0.0/8")}))
	if len(lines) != 1 || lines[0]["network"] != "198.51.100.0/24" {
		t.Errorf("linhas = %v, esperado a rede do cliente e não a do proxy", lines)
	}
}

func TestLogNetwork(t *testing.T) {
	cases := map[netip.Addr]string{
		netip.MustParseAddr("203.0.113.7"):          "203.0.113.0/24",
		netip.MustParseAddr("2001:db8:1:2:3:4:5:6"): "2001:db8:1::/48",
		netip.MustParseAddr("2001:db8:1:2::"):       "2001:db8:1::/48",
		netip.IPv6Unspecified():                     "desconhecida",
		{}:                                          "desconhecida",
	}
	for in, want := range cases {
		if got := logNetwork(in); got != want {
			t.Errorf("logNetwork(%v) = %q, esperado %q", in, got, want)
		}
	}
}
