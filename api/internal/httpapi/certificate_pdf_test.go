package httpapi

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

type fileStub struct {
	code           string
	account, event uuid.UUID
	err            error
	reads          int
}

func (f *fileStub) CheckCode(_ context.Context, code string) (string, time.Time, error) {
	f.reads++
	if code != f.code {
		return "", time.Time{}, pgx.ErrNoRows
	}
	return "Teste <x>", time.Date(2030, 7, 17, 2, 0, 0, 0, time.UTC), f.err
}

func (f *fileStub) CertificatePDF(_ context.Context, account, event uuid.UUID) ([]byte, error) {
	if account != f.account || event != f.event {
		return nil, pgx.ErrNoRows
	}
	return []byte("%PDF-TESTE"), f.err
}

func TestCertificateFiles(t *testing.T) {
	var logs bytes.Buffer
	log := slog.New(slog.NewTextHandler(&logs, nil))
	files := &fileStub{code: certificate.NewCode(), account: uuid.NewV7(), event: uuid.NewV7()}
	sessions := &fakeSessions{current: session.Current{Account: session.Account{ID: files.account}}}
	mux := http.NewServeMux()
	registerCertificatePDF(mux, newLimiter(8, log), sessions, log, files)
	router := logRequests(log, mux)
	request := func(path string, auth bool, want int) *httptest.ResponseRecorder {
		t.Helper()
		r := httptest.NewRequest("GET", path, nil)
		if auth {
			r.Header.Set("Authorization", "Bearer rdl_at_"+strings.Repeat("A", 43))
		}
		w := httptest.NewRecorder()
		router.ServeHTTP(w, r)
		if w.Code != want || !strings.Contains(w.Header().Get("Cache-Control"), "no-store") ||
			!strings.Contains(w.Header().Get("X-Robots-Tag"), "noindex") || w.Header().Get("Referrer-Policy") != "no-referrer" {
			t.Fatalf("status %d, esperado %d, ou faltou a proteção da resposta", w.Code, want)
		}
		return w
	}
	check := "/v/" + files.code
	page := request(check, false, 200).Body.String()
	if !strings.Contains(page, "Teste &lt;x&gt;") || !strings.Contains(page, "16/07/2030") || !strings.Contains(page, "AMOSTRA SEM VALIDADE") ||
		strings.Contains(page, files.code) || strings.Contains(page, files.event.String()) || strings.Contains(page, "<x>") {
		t.Fatal("verificação não escapou ou divulgou informações indevidas")
	}
	missing := request("/v/invalido", false, 404)
	if files.reads != 1 || missing.Body.String() != request("/v/"+certificate.NewCode(), false, 404).Body.String() {
		t.Fatal("código inválido consultado ou 404 distinguível")
	}
	private := "/v1/certificates/" + files.event.String() + "/pdf"
	request(private, false, 401)
	request("/v1/certificates/nao-e-uuid/pdf", true, 404)
	request("/v1/certificates/"+uuid.NewV7().String()+"/pdf", true, 404)
	res := request(private, true, 200)
	if res.Header().Get("Content-Type") != "application/pdf" || res.Body.String() != "%PDF-TESTE" {
		t.Fatal("arquivo incorreto")
	}
	files.err = errors.New("segredo " + files.code)
	request(check, false, 503)
	request(private, true, 500)
	if strings.Contains(logs.String(), files.code) || strings.Contains(logs.String(), files.event.String()) || strings.Contains(logs.String(), "segredo") {
		t.Fatal("registro não deve conter código nem id do pedido")
	}
}
