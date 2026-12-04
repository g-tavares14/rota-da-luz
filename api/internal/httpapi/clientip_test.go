package httpapi

import (
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

func TestRealIP(t *testing.T) {
	trusted := []netip.Prefix{
		netip.MustParsePrefix("10.0.0.0/8"),
		netip.MustParsePrefix("2001:db8:ffff::/48"),
	}
	cases := []struct {
		name    string
		remote  string
		forward []string
		want    string
	}{
		{"sem proxy, o cabeçalho é ignorado", "203.0.113.7:51234", []string{"198.51.100.1"}, "203.0.113.7"},
		{"proxy sem cabeçalho", "10.0.0.5:443", nil, "10.0.0.5"},
		{"proxy com o cliente", "10.0.0.5:443", []string{"198.51.100.1"}, "198.51.100.1"},
		{"o cliente inventa à esquerda", "10.0.0.5:443", []string{"1.2.3.4, 198.51.100.1"}, "198.51.100.1"},
		{"dois proxies", "10.0.0.5:443", []string{"198.51.100.1, 10.0.0.9"}, "198.51.100.1"},
		{"várias linhas do cabeçalho", "10.0.0.5:443", []string{"1.2.3.4", "198.51.100.1, 10.0.0.9"}, "198.51.100.1"},
		{"IPv6 atrás de proxy IPv6", "[2001:db8:ffff::1]:443", []string{"2001:db8:1:2::abcd"}, "2001:db8:1:2::abcd"},
		{"IPv4 dentro de IPv6", "10.0.0.5:443", []string{"::ffff:198.51.100.1"}, "198.51.100.1"},
		{"item que não é IP para no proxy", "10.0.0.5:443", []string{"198.51.100.1, lixo"}, "10.0.0.5"},
		{"só proxies", "10.0.0.5:443", []string{"10.0.0.7, 10.0.0.9"}, "10.0.0.7"},
		{"endereço da conexão inválido", "sem-porta", []string{"198.51.100.1"}, "::"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if got := realIP(c.remote, c.forward, trusted).String(); got != c.want {
				t.Errorf("IP = %s, esperado %s", got, c.want)
			}
		})
	}
}

// O IP que chega ao serviço de códigos é o do cliente, só quando o
// balanceador está em TRUSTED_PROXIES.
func TestRouterUsesTrustedProxies(t *testing.T) {
	for _, c := range []struct {
		name    string
		trusted []netip.Prefix
		want    string
	}{
		{"sem proxies configurados", nil, "10.0.0.5"},
		{"com o balanceador na lista", []netip.Prefix{netip.MustParsePrefix("10.0.0.0/8")}, "2001:db8:1:2::"},
	} {
		t.Run(c.name, func(t *testing.T) {
			codes := &fakeCodes{sent: verification.Sent{}}
			router := NewRouter(fakeDB{}, codes, nil, nil, nil, discardLog, WithTrustedProxies(c.trusted))
			req := httptest.NewRequest(http.MethodPost, "/v1/verifications",
				strings.NewReader(`{"channel":"sms","destination":"1","purpose":"app_login"}`))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("X-Forwarded-For", "2001:db8:1:2:aaaa::1")
			req.RemoteAddr = "10.0.0.5:443"
			router.ServeHTTP(httptest.NewRecorder(), req)
			if got := codes.got.IP.String(); got != c.want {
				t.Errorf("IP = %s, esperado %s", got, c.want)
			}
		})
	}
}
