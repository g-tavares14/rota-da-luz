package httpapi

import (
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

func TestPanelOrigins(t *testing.T) {
	for _, tc := range []struct {
		origin              string
		prod, valid, secure bool
	}{
		{"", false, true, false}, {"", true, false, false}, {"http://exemplo.org", false, false, false},
		{"http://localhost:5173", true, false, false}, {"https://exemplo.org/path", true, false, false},
		{"https://exemplo.org", true, true, true}, {"https://exemplo.org", false, true, true},
	} {
		opt, err := WithPanel(postgres.Panel{}, nil, verification.Hasher{}, tc.origin, tc.prod, slog.Default())
		if (err == nil) != tc.valid {
			t.Fatalf("origem %q: %v", tc.origin, err)
		}
		if err != nil {
			continue
		}
		var options routerOptions
		opt(&options)
		w := httptest.NewRecorder()
		options.panel.setCookie(w, "rdl_ps_exemplo", 0)
		res := w.Result()
		c := res.Cookies()[0]
		res.Body.Close()
		if c.Secure != tc.secure || !c.HttpOnly || c.SameSite != http.SameSiteStrictMode || !tc.secure && c.Name != "rdl_session" {
			t.Fatal("cookie incompatível com a origem")
		}
	}
}
