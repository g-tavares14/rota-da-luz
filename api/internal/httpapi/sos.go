package httpapi

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

type sosAPI struct {
	store     postgres.Incidents
	simulator verification.SMSSender
	log       *slog.Logger
}

// WithSOS aceita um simulador privado para desenvolvimento. Não há
// provedor de produção configurado e o console não pode receber o texto.
func WithSOS(store postgres.Incidents, simulator verification.SMSSender, log *slog.Logger) Option {
	return func(o *routerOptions) { o.sos = &sosAPI{store, simulator, log} }
}

func (p *sosAPI) register(m *http.ServeMux, sessions AppSessions) {
	// A criação não disputa vagas com pedidos comuns ou lotes (decisão 0024).
	m.HandleFunc("POST /v1/sos", noStoreSOS(requireApp(sessions, p.log, p.open)))
	m.HandleFunc("GET /v1/sos/{id}", noStoreSOS(requireApp(sessions, p.log, p.get)))
	m.HandleFunc("PUT /v1/sos/{id}/position", noStoreSOS(requireApp(sessions, p.log, p.update)))
}

func (p *sosAPI) open(w http.ResponseWriter, r *http.Request) {
	var body incident.Request
	if !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	id, ok := incident.ParseID(body.ID)
	if !ok || !incident.ValidTime(body.RecordedAt) {
		writeError(w, p.log, 400, "invalid_request", msgInvalidRequest)
		return
	}
	account := appSessionFrom(r.Context()).Account.ID
	reading := body.Reading(time.Now())
	// Mesmo que a conexão caia, terminar a gravação depois de receber o SOS.
	ctx, cancel := context.WithTimeout(context.WithoutCancel(r.Context()), 4*time.Second)
	defer cancel()
	state, phone, created, err := p.store.Open(ctx, account, id, body.RecordedAt, reading)
	if err != nil {
		p.failure(w, err)
		return
	}
	if created && phone != "" {
		state.ContactStatus = p.notify(ctx, account, id, phone, reading)
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	writeJSON(w, p.log, status, state)
}

func (p *sosAPI) notify(ctx context.Context, account, id uuid.UUID, phone string, pos incident.Reading) string {
	status := "failed"
	if p.simulator != nil {
		sendCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
		defer cancel()
		if p.simulator.Send(sendCtx, phone, incidentMessage(id, pos)) == nil {
			status = "simulated"
		}
	}
	if err := p.store.Contact(ctx, account, id, status); err != nil {
		p.log.Warn("não foi possível atualizar o estado do aviso", "incident_id", id.String())
	}
	return status
}

func incidentMessage(id uuid.UUID, pos incident.Reading) string {
	text := "SOS Rota da Luz. Preciso de ajuda. Ref. " + id.String() + ". "
	if pos.At == nil {
		return text + "Posição indisponível."
	}
	local := pos.At.In(time.FixedZone("Brasília", -3*60*60))
	return text + fmt.Sprintf("Última posição às %s (Brasília), precisão de %.1f m. https://maps.google.com/?q=%.6f,%.6f", local.Format("15:04"), *pos.Accuracy, *pos.Lat, *pos.Lon)
}

func (p *sosAPI) get(w http.ResponseWriter, r *http.Request) {
	id, ok := incident.ParseID(r.PathValue("id"))
	if !ok {
		p.failure(w, pgx.ErrNoRows)
		return
	}
	state, err := p.store.Get(r.Context(), appSessionFrom(r.Context()).Account.ID, id)
	if err != nil {
		p.failure(w, err)
		return
	}
	writeJSON(w, p.log, 200, state)
}

func (p *sosAPI) update(w http.ResponseWriter, r *http.Request) {
	id, ok := incident.ParseID(r.PathValue("id"))
	if !ok {
		p.failure(w, pgx.ErrNoRows)
		return
	}
	var body incident.Request
	if !decodeJSONBody(w, r, p.log, &body) {
		return
	}
	reading := body.Reading(time.Now())
	if reading.At == nil {
		writeError(w, p.log, 422, "invalid_position", "Envie uma posição recente com horário e precisão.")
		return
	}
	if err := p.store.Update(r.Context(), appSessionFrom(r.Context()).Account.ID, id, reading); err != nil {
		p.failure(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (p *sosAPI) failure(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		writeError(w, p.log, 404, "incident_not_found", "Ocorrência não encontrada.")
	case errors.Is(err, incident.ErrClosed):
		writeError(w, p.log, 409, "incident_closed", "Esta ocorrência já foi encerrada.")
	default:
		// O detalhe de uma falha do banco pode conter dados pessoais.
		p.log.Error("falha ao processar ocorrência")
		writeError(w, p.log, 500, "internal_error", msgInternal)
	}
}

func noStoreSOS(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		next(w, r)
	}
}
