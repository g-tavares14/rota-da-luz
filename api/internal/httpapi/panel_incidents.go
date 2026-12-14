package httpapi

import (
	"errors"
	"net/http"
	"strings"
	"unicode/utf8"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
)

func (p *panelAPI) incidentRoutes(m *http.ServeMux, fast *concurrencyLimiter) {
	m.HandleFunc("GET /v1/panel/incidents", fast.wrap(p.authorize(p.incidents, p.store.Observe)))
	m.HandleFunc("GET /v1/panel/incidents/{id}", fast.wrap(p.authorize(p.incidentDetail, p.store.Observe)))
	m.HandleFunc("POST /v1/panel/incidents/{id}/acknowledge", fast.wrap(p.protect(p.acknowledge)))
	m.HandleFunc("POST /v1/panel/incidents/{id}/close", fast.wrap(p.protect(p.closeIncident)))
}

func (p *panelAPI) incidents(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	data, err := p.store.ActiveIncidents(r.Context())
	p.result(w, r, data, err)
}

func (p *panelAPI) incidentID(w http.ResponseWriter, r *http.Request) (uuid.UUID, bool) {
	id, ok := incident.ParseID(r.PathValue("id"))
	if !ok {
		writeError(w, p.log, 400, "invalid_request", msgInvalidRequest)
	}
	return id, ok
}

func (p *panelAPI) incidentDetail(w http.ResponseWriter, r *http.Request, user postgres.PanelUser) {
	id, ok := p.incidentID(w, r)
	if !ok {
		return
	}
	data, err := p.store.ActiveIncident(r.Context(), id, user.ID)
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, p.log, 404, "incident_not_active", "Ocorrência não encontrada ou já encerrada.")
		return
	}
	if err != nil {
		p.log.Error("falha ao consultar a ocorrência")
		writeError(w, p.log, 500, "internal_error", msgInternal)
		return
	}
	p.result(w, r, data, nil)
}

func (p *panelAPI) acknowledge(w http.ResponseWriter, r *http.Request, u postgres.PanelUser) {
	id, ok := p.incidentID(w, r)
	if !ok || !decodeJSONBody(w, r, p.log, &struct{}{}) {
		return
	}
	p.result(w, r, nil, p.store.AcknowledgeIncident(r.Context(), id, u.ID))
}

func (p *panelAPI) closeIncident(w http.ResponseWriter, r *http.Request, u postgres.PanelUser) {
	id, ok := p.incidentID(w, r)
	var body struct{ Reason string }
	if !ok || !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	reason := strings.TrimSpace(body.Reason)
	if reason == "" || utf8.RuneCountInString(reason) > 500 {
		writeError(w, p.log, 422, "invalid_reason", "Informe o motivo em até 500 caracteres.")
		return
	}
	p.result(w, r, nil, p.store.CloseIncident(r.Context(), id, u.ID, reason))
}
