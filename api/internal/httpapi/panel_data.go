package httpapi

import (
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"strings"
	"unicode/utf8"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/jackc/pgx/v5"
)

func (p *panelAPI) dataRoutes(m *http.ServeMux, fast *concurrencyLimiter) {
	// Downloads longos têm limite próprio e passam pela mesma sessão da lista.
	m.HandleFunc("GET /v1/panel/pilgrims.csv", newLimiter(2, p.log).wrap(p.protect(pilgrimCSV(p.store.ExportPilgrims, p.log))))
	for path, handler := range map[string]protectedPanel{
		"GET /v1/panel/overview":      p.overview,
		"GET /v1/panel/points":        p.points,
		"PUT /v1/panel/points/{id}":   p.editPoint,
		"GET /v1/panel/pilgrims":      p.pilgrims,
		"GET /v1/panel/reviews":       p.reviews,
		"POST /v1/panel/reviews/{id}": p.decide,
	} {
		m.HandleFunc(path, fast.wrap(p.protect(handler)))
	}
}

func (p *panelAPI) result(w http.ResponseWriter, r *http.Request, data json.RawMessage, err error) {
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		writeError(w, p.log, 409, "conflict", "Confira os dados e atualize a página. O registro pode ter mudado.")
	case err != nil:
		writeInternalError(w, r, p.log, "falha ao consultar ou atualizar o painel", err)
	case data == nil:
		w.WriteHeader(204)
	default:
		writeJSON(w, p.log, 200, data)
	}
}
func (p *panelAPI) overview(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	data, err := p.store.Overview(r.Context())
	p.result(w, r, data, err)
}
func (p *panelAPI) points(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	data, err := p.store.Points(r.Context())
	p.result(w, r, data, err)
}
func (p *panelAPI) reviews(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	data, err := p.store.Reviews(r.Context())
	p.result(w, r, data, err)
}
func (p *panelAPI) pilgrims(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	q := r.URL.Query()
	offset, err := strconv.Atoi(q.Get("offset"))
	if q.Get("offset") != "" && err != nil || offset < 0 || len(q.Get("q")) > 400 {
		writeError(w, p.log, 400, "invalid_request", msgInvalidRequest)
		return
	}
	data, err := p.store.Pilgrims(r.Context(), strings.TrimSpace(q.Get("q")), offset)
	p.result(w, r, data, err)
}
func (p *panelAPI) editPoint(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	var body struct {
		Lat, Lon        *float64
		Radius, Version int
	}
	if !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil || body.Lat == nil || body.Lon == nil || *body.Lat < -90 || *body.Lat > 90 || *body.Lon < -180 || *body.Lon > 180 || body.Radius < 30 || body.Radius > 1000 || body.Version < 1 || body.Version > 2147483647 {
		writeError(w, p.log, 422, "invalid_point", "Confira as coordenadas e o raio de 30 a 1.000 metros.")
		return
	}
	err = p.store.EditPoint(r.Context(), id, body.Version, body.Radius, *body.Lat, *body.Lon)
	p.result(w, r, nil, err)
}
func (p *panelAPI) decide(w http.ResponseWriter, r *http.Request, u postgres.PanelUser) {
	var body struct{ Decision, Reason string }
	if !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	id, err := uuid.Parse(r.PathValue("id"))
	body.Reason = strings.TrimSpace(body.Reason)
	if err != nil || body.Decision != "approved" && body.Decision != "rejected" || body.Reason == "" || utf8.RuneCountInString(body.Reason) > 500 {
		writeError(w, p.log, 422, "invalid_review", "Escolha a decisão e informe o motivo em até 500 caracteres.")
		return
	}
	p.result(w, r, nil, p.store.Decide(r.Context(), id, u.ID, body.Decision, body.Reason))
}
