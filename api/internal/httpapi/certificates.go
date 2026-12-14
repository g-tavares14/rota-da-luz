package httpapi

import (
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"unicode/utf8"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/jackc/pgx/v5"
)

type certificateAPI struct{ store *postgres.Certificates }

// WithCertificates ativa somente as rotas do ensaio local.
func WithCertificates(store *postgres.Certificates) Option {
	return func(o *routerOptions) { o.certificates = &certificateAPI{store} }
}

func (c *certificateAPI) register(m *http.ServeMux, fast *concurrencyLimiter, sessions AppSessions, p *panelAPI, log *slog.Logger) {
	registerCertificatePDF(m, fast, sessions, log, c.store)
	m.HandleFunc("GET /v1/certificates/{id}", certificateHeaders(fast.wrap(requireApp(sessions, log, c.status(log)))))
	if p != nil {
		m.HandleFunc("GET /v1/panel/certificates", fast.wrap(p.protect(c.list(log))))
		m.HandleFunc("POST /v1/panel/certificates/{id}/decision", fast.wrap(p.protect(c.decide(log))))
	}
}

func certificateError(w http.ResponseWriter, log *slog.Logger, err error) {
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		writeError(w, log, 404, "certificate_not_found", certificateNotFound)
	case errors.Is(err, postgres.ErrCertificateForbidden):
		writeError(w, log, 403, "forbidden", "Sem permissão para conferir certificados.")
	case errors.Is(err, postgres.ErrCertificateConflict):
		writeError(w, log, 409, "conflict", "Recarregue o pedido e confira as passagens.")
	default:
		writeError(w, log, 500, "internal_error", msgInternal)
	}
}

func (c *certificateAPI) status(log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		id, ok := incident.ParseID(r.PathValue("id"))
		if !ok {
			certificateError(w, log, pgx.ErrNoRows)
			return
		}
		status, err := c.store.Status(r.Context(), appSessionFrom(r.Context()).Account.ID, id)
		if err != nil {
			certificateError(w, log, err)
			return
		}
		writeJSON(w, log, 200, map[string]string{"id": id.String(), "status": status})
	}
}

func (c *certificateAPI) list(log *slog.Logger) protectedPanel {
	return func(w http.ResponseWriter, r *http.Request, u postgres.PanelUser) {
		items, err := c.store.List(r.Context(), u.ID)
		if err != nil {
			certificateError(w, log, err)
			return
		}
		writeJSON(w, log, 200, map[string]any{"items": items})
	}
}

func (c *certificateAPI) decide(log *slog.Logger) protectedPanel {
	return func(w http.ResponseWriter, r *http.Request, u postgres.PanelUser) {
		var body struct{ Decision, Reason string }
		if !decodeJSONBody(w, r, log, &body) {
			return
		}
		id, ok := incident.ParseID(r.PathValue("id"))
		if !ok {
			certificateError(w, log, pgx.ErrNoRows)
			return
		}
		reason := strings.TrimSpace(body.Reason)
		if body.Decision != "approved" && body.Decision != "rejected" || reason == "" || utf8.RuneCountInString(reason) > 500 || strings.ContainsRune(reason, 0) {
			writeError(w, log, 422, "invalid_review", "Escolha a decisão e informe o motivo em até 500 caracteres.")
			return
		}
		if err := c.store.Decide(r.Context(), id, u.ID, body.Decision, reason); err != nil {
			certificateError(w, log, err)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}
}
