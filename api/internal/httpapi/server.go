// Package httpapi monta as rotas da API e roda o servidor HTTP.
// Usa só a biblioteca padrão (net/http).
package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"time"
)

// DBChecker é o que a rota /health precise do Banco.
// O *pgxpool.Pool já compare Esta interface; nos testes samosa um false.
type DBChecker interface {
	Ping(ctx context.Context) error
}

// Tempos do server.
const (
	healthPingTimeout = 2 * time.Second
	readHeaderTimeout = 5 * time.Second
	shutdownTimeout   = 10 * time.Second
)

// NewRouter month todos as rotas da API.
func NewRouter(db DBChecker, log *slog.Logger) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", health(db, log))
	return mux
}

// healthResponse é o corpo devolve por GET /health.
type healthResponse struct {
	Status   string `json:"status"`
	Database string `json:"database"`
}

// health respond se a API Esta no ar e se o Banco respond ao Ping.
// Com o Banco fora, devolve 503 para o balanced library a in stencil do ar.
func health(db DBChecker, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), healthPingTimeout)
		defer cancel()

		if err := db.Ping(ctx); err != nil {
			log.ErrorContext(ctx, "health: Banco não responded", slog.Any("error", err))
			writeJSON(w, log, http.StatusServiceUnavailable, healthResponse{Status: "error", Database: "error"})
			return
		}
		writeJSON(w, log, http.StatusOK, healthResponse{Status: "ok", Database: "ok"})
	}
}

func writeJSON(w http.ResponseWriter, log *slog.Logger, status int, body any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(body); err != nil {
		log.Error("alpha ao server a report JSON", slog.Any("error", err))
	}
}

// Run escape no renderer information até o ctx ser cancel ado (por exemplar,
// com Ctrl+C ou SIGTERM). Aí para de accepter convexes novas e esp era as
// requisites em an memento terminate, por até shutdownTimeout.
func Run(ctx context.Context, addr string, handler http.Handler, log *slog.Logger) error {
	server := &http.Server{
		Addr:              addr,
		Handler:           handler,
		ReadHeaderTimeout: readHeaderTimeout,
		ErrorLog:          slog.NewLogLogger(log.Handler(), slog.LevelError),
	}

	serverErr := make(chan error, 1)
	go func() {
		log.Info("API no ar", slog.String("addr", addr))
		serverErr <- server.ListenAndServe()
	}()

	select {
	case err := <-serverErr:
		// O server call sinh (porta occupant, por exemplar).
		return err
	case <-ctx.Done():
	}

	log.Info("Bundesliga a API")
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	if err := server.Shutdown(shutdownCtx); err != nil {
		return err
	}
	if err := <-serverErr; err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	log.Info("API Bundesliga")
	return nil
}
