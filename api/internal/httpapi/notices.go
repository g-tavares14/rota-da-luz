package httpapi

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"time"
	"unicode/utf8"
	"uuid"

	"github.com/jackc/pgx/v5"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
)

type noticeAPI struct {
	store postgres.Notices
	log   *slog.Logger
}

func (p *panelAPI) noticeRoutes(m *http.ServeMux, fast *concurrencyLimiter) {
	n := noticeAPI{postgres.Notices{Pool: p.store.Pool}, p.log}
	register := func(pattern string, handler http.HandlerFunc) {
		limited := fast.wrap(handler)
		m.HandleFunc(pattern, func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Cache-Control", "no-store")
			limited(w, r)
		})
	}
	register("GET /v1/route/notices", n.list)
	register("GET /v1/panel/notices", p.authorize(func(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
		n.list(w, r)
	}, p.store.Observe))
	register("POST /v1/panel/notices", p.protect(n.publish))
	register("POST /v1/panel/notices/{id}/close", p.protect(n.close))
}

func (n noticeAPI) list(w http.ResponseWriter, r *http.Request) {
	data, err := n.store.Active(r.Context())
	if err != nil {
		n.failure(w, err)
		return
	}
	writeJSON(w, n.log, http.StatusOK, data)
}

var noticeErrors = []mappedError{
	{pgx.ErrNoRows, 404, "route_not_found", msgRouteNotFound},
	{postgres.ErrNoticeConflict, 409, "notice_conflict", "Confira a versão da rota e os avisos já publicados."},
	{postgres.ErrInvalidNotice, 422, "invalid_notice", "Confira as etapas, o texto e a validade do aviso (até sete dias)."},
}

func (n noticeAPI) failure(w http.ResponseWriter, err error) {
	if !writeMappedError(w, n.log, err, noticeErrors) {
		// O log do pedido registra a rota e o status, não a mensagem do
		// banco, que pode incluir o texto do aviso.
		writeError(w, n.log, 500, "internal_error", msgInternal)
	}
}

// Apenas um objeto, com as chaves exatas, sem campos extras nem repetidos.
// Um encerramento exige {} e não aceita null ou um segundo valor JSON.
func readNoticeObject(w http.ResponseWriter, r *http.Request, fields map[string]any) bool {
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxRequestBody))
	if err != nil || !utf8.Valid(body) || !json.Valid(body) {
		return false
	}
	dec := json.NewDecoder(bytes.NewReader(body))
	if token, err := dec.Token(); err != nil || token != json.Delim('{') {
		return false
	}
	for dec.More() {
		token, err := dec.Token()
		key, ok := token.(string)
		if err != nil || !ok || fields[key] == nil || dec.Decode(fields[key]) != nil {
			return false
		}
		delete(fields, key)
	}
	return true
}

// time.Parse também aceita vírgula, hora sem zero à esquerda e alguns
// deslocamentos inválidos; o contrato exige RFC 3339 com fuso explícito.
var noticeTimestamp = regexp.MustCompile(`^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?(Z|[+-]([01]\d|2[0-3]):[0-5]\d)$`)

func (n noticeAPI) publish(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	var in postgres.Notice
	var id, expires string
	if !readNoticeObject(w, r, map[string]any{
		"id": &id, "route_version": &in.RouteVersion, "stages": &in.Stages,
		"kind": &in.Kind, "title": &in.Title, "message": &in.Message, "expires_at": &expires,
	}) {
		writeError(w, n.log, 400, "invalid_request", msgInvalidRequest)
		return
	}
	var err error
	in.ID, err = uuid.Parse(id)
	if err != nil || !noticeTimestamp.MatchString(expires) {
		n.failure(w, postgres.ErrInvalidNotice)
		return
	}
	in.ExpiresAt, err = time.Parse(time.RFC3339, expires)
	if err != nil {
		n.failure(w, postgres.ErrInvalidNotice)
		return
	}
	result, err := n.store.Publish(r.Context(), in)
	if err != nil {
		n.failure(w, err)
		return
	}
	status := http.StatusOK
	if result.Created {
		status = http.StatusCreated
	}
	writeJSON(w, n.log, status, map[string]any{"id": in.ID.String(), "active": result.Active})
}

func (n noticeAPI) close(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil || id == uuid.Nil() || !readNoticeObject(w, r, nil) {
		writeError(w, n.log, 400, "invalid_request", msgInvalidRequest)
		return
	}
	err = n.store.Close(r.Context(), id)
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		writeError(w, n.log, 404, "notice_not_found", "Aviso não encontrado.")
	case err != nil:
		n.failure(w, err)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}
