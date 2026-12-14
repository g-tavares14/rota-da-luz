package httpapi

import (
	"context"
	"errors"
	"fmt"
	"html"
	"log/slog"
	"net/http"
	"strconv"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
)

type certificateFiles interface {
	CheckCode(context.Context, string) (string, time.Time, error)
	CertificatePDF(context.Context, uuid.UUID, uuid.UUID) ([]byte, error)
}

func registerCertificatePDF(mux *http.ServeMux, fast *concurrencyLimiter, sessions AppSessions, log *slog.Logger, store certificateFiles) {
	mux.HandleFunc("GET /v/{code}", certificateHeaders(fast.wrap(verifyCertificate(store))))
	mux.HandleFunc("GET /v1/certificates/{id}/pdf", certificateHeaders(fast.wrap(requireApp(sessions, log, downloadCertificate(store, log)))))
}

func certificateHeaders(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("Cache-Control", "private, no-store")
		h.Set("Referrer-Policy", "no-referrer")
		h.Set("X-Robots-Tag", "noindex, nofollow, noarchive")
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
		next(w, r)
	}
}

const certificateNotFound = "Certificado não encontrado"

// Só o emissor e a data podem sair. Não repetir o código, nem registrar
// dados ou detalhes do banco. O QR comprova o código, não uma identidade.
func verifyCertificate(store certificateFiles) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		code := r.PathValue("code")
		if !certificate.ValidCode(code) {
			http.Error(w, certificateNotFound, http.StatusNotFound)
			return
		}
		issuer, at, err := store.CheckCode(r.Context(), code)
		if errors.Is(err, pgx.ErrNoRows) {
			http.Error(w, certificateNotFound, http.StatusNotFound)
			return
		}
		if err != nil {
			http.Error(w, "Consulta temporariamente indisponível.", http.StatusServiceUnavailable)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = fmt.Fprintf(w, `<!doctype html><html lang="pt-BR"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Verificação de teste | Rota da Luz</title>
<main><h1>AMOSTRA SEM VALIDADE</h1><p>Emissão de teste confirmada.</p>
<dl><dt>Emissor</dt><dd>%s</dd><dt>Data de emissão</dt><dd>%s</dd></dl>
<p>A consulta confirma apenas o código de teste, não a identidade de quem o apresenta.</p></main></html>`, html.EscapeString(issuer), certificate.LocalDate(at))
	}
}

func downloadCertificate(store certificateFiles, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		event, ok := incident.ParseID(r.PathValue("id"))
		if !ok {
			certificateError(w, log, pgx.ErrNoRows)
			return
		}
		pdf, err := store.CertificatePDF(r.Context(), appSessionFrom(r.Context()).Account.ID, event)
		if err != nil {
			certificateError(w, log, err)
			return
		}
		h := w.Header()
		h.Set("Content-Type", "application/pdf")
		h.Set("Content-Length", strconv.Itoa(len(pdf)))
		h.Set("Content-Disposition", `attachment; filename="certificado-amostra.pdf"`)
		_, _ = w.Write(pdf)
	}
}
