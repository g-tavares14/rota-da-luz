package httpapi

import (
	"context"
	"crypto/ed25519"
	"encoding/json"
	"io"
	"log/slog"
	"mime"
	"net/http"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/incident"
	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
)

// StampStore grava os itens válidos e responde na ordem de entrada.
type StampStore interface {
	Save(context.Context, uuid.UUID, []stamp.Item) ([]stamp.Result, error)
	EndWalk(context.Context, uuid.UUID, uuid.UUID) error
}

// WithStamps configura a fila, o endereço exclusivo de carimbos e o fim da adesão.
func WithStamps(store StampStore, key ed25519.PublicKey) Option {
	return func(o *routerOptions) { o.stamps = &stampEndpoint{store, key} }
}

type stampEndpoint struct {
	store StampStore
	key   ed25519.PublicKey
}

func (e *stampEndpoint) handler(log *slog.Logger, positions, certificates bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if media, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type")); media != "application/json" {
			writeError(w, log, 415, "unsupported_media_type", msgNotJSON)
			return
		}
		const limit = 256 << 10
		body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, limit))
		if err != nil {
			writeError(w, log, 413, "batch_too_large", "Reduza o tamanho do lote.")
			return
		}
		var batch struct {
			Items []json.RawMessage `json:"items"`
		}
		if json.Unmarshal(body, &batch) != nil || len(batch.Items) < 1 || len(batch.Items) > 200 {
			writeError(w, log, 400, "invalid_batch", msgInvalidRequest)
			return
		}
		results, items, indices := validItems(batch.Items, e.key, positions, certificates)
		if len(items) > 0 {
			account := appSessionFrom(r.Context()).Account
			saved, err := e.store.Save(r.Context(), account.ID, items)
			if err != nil {
				log.Error("falha ao guardar o lote da fila")
				writeError(w, log, 500, "internal_error", msgInternal)
				return
			}
			for n, index := range indices {
				results[index] = saved[n]
			}
		}
		writeJSON(w, log, 200, map[string]any{"results": results})
	}
}

func validItems(rawItems []json.RawMessage, key ed25519.PublicKey, positions, certificates bool) ([]stamp.Result, []stamp.Item, []int) {
	results := make([]stamp.Result, len(rawItems))
	var items []stamp.Item
	var indices []int
	for n, raw := range rawItems {
		item, result := stamp.Decode(raw, key)
		if item.Position != nil && !positions || item.Type == stamp.CertificateRequest && !certificates {
			result = stamp.Result{ID: item.ID, Status: "rejected", Error: "invalid_item"}
		}
		results[n] = result
		if result.Error == "" {
			indices = append(indices, n)
			items = append(items, item)
		}
	}
	return results, items, indices
}

func (e *stampEndpoint) endWalk(log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		id, ok := incident.ParseID(r.PathValue("id"))
		if !ok {
			writeError(w, log, 400, "invalid_request", msgInvalidRequest)
			return
		}
		if !decodeJSONBody(w, r, log, &struct{}{}) {
			return
		}
		if err := e.store.EndWalk(r.Context(), appSessionFrom(r.Context()).Account.ID, id); err != nil {
			log.Error("falha ao encerrar o compartilhamento")
			writeError(w, log, 500, "internal_error", msgInternal)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}
}
