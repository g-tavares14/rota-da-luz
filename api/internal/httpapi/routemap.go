package httpapi

import (
	"errors"
	"io"
	"log/slog"
	"net/http"
	"time"
)

// RouteMap é o arquivo do mapa offline. O *routemap.Map cumpre esta
// interface; nos testes entra um falso.
type RouteMap interface {
	// ETag é o ETag forte do arquivo.
	ETag() string
	// Content devolve um leitor do arquivo inteiro só para um download.
	Content() io.ReadSeeker
}

// WithRouteMap liga GET /v1/route/map ao arquivo do mapa. Sem esta opção,
// a rota responde 404 (a API subiu sem ROUTE_TILES_FILE).
func WithRouteMap(m RouteMap) Option {
	return func(o *routerOptions) { o.routeMap = m }
}

// mapWriteTimeout é o prazo para o download do mapa sair inteiro: 10 MB a
// ~130 kbit/s. Abaixo disso, o download cai e o app retoma com Range
// (docs/mapa-offline/README.md, seção 4.3).
const mapWriteTimeout = 10 * time.Minute

// msgMapNotFound é a mensagem do 404 quando a API subiu sem o mapa.
const msgMapNotFound = "O mapa offline ainda não está disponível. Tente de novo mais tarde."

// routeMap atende GET /v1/route/map (docs/mapa-offline/README.md, seção
// 4.2). Público, como o pacote. O http.ServeContent cuida do Range, do
// If-Range, do If-None-Match e do HEAD; o arquivo já vem comprimido por
// dentro, então sai sem gzip e com ETag forte.
func routeMap(m RouteMap, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if m == nil {
			writeError(w, log, http.StatusNotFound, "map_not_found", msgMapNotFound)
			return
		}
		// O prazo do servidor (writeTimeout) é para respostas pequenas;
		// numa rede lenta, 10 MB levam minutos.
		err := http.NewResponseController(w).SetWriteDeadline(time.Now().Add(mapWriteTimeout))
		if err != nil && !errors.Is(err, http.ErrNotSupported) {
			log.WarnContext(r.Context(), "não deu para estender o prazo do download do mapa", slog.Any("error", err))
		}

		h := w.Header()
		h.Set("ETag", m.ETag())
		// Pode ser guardado, mas sempre confere a versão antes de usar.
		h.Set("Cache-Control", "public, no-cache")
		h.Set("Content-Type", "application/vnd.pmtiles")
		http.ServeContent(w, r, "", time.Time{}, m.Content())
	}
}
