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

// DBChecker é o que a rota /health precisa do banco.
// O *pgxpool.Pool já cumpre esta interface; nos testes entra um falso.
type DBChecker interface {
	Ping(ctx context.Context) error
}

// Tempos do servidor.
const (
	healthPingTimeout = 2 * time.Second
	readHeaderTimeout = 5 * time.Second
	shutdownTimeout   = 10 * time.Second
)

// NewRouter monta todas as rotas da API.
func NewRouter(db DBChecker, codes Codes, sessions AppSessions, profiles Profiles, log *slog.Logger, opts ...Option) http.Handler {
	var o routerOptions
	for _, opt := range opts {
		opt(&o)
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", health(db, log))
	mux.HandleFunc("POST /v1/verifications", requestCode(codes, log))
	mux.HandleFunc("POST /v1/verifications/{id}/confirmation", confirmCode(codes, log))
	mux.HandleFunc("POST /v1/sessions/refresh", refreshSession(sessions, log))
	mux.HandleFunc("DELETE /v1/sessions/current", requireApp(sessions, log, logout(sessions, log)))
	mux.HandleFunc("GET /v1/me", requireApp(sessions, log, me(profiles, log)))
	mux.HandleFunc("PUT /v1/me/profile", requireApp(sessions, log, saveProfile(profiles, log)))
	return resolveClientIP(o.trustedProxies, mux)
}

// healthResponse é o corpo devolvido por GET /health.
type healthResponse struct {
	Status   string `json:"status"`
	Database string `json:"database"`
}

// health responde se a API está no ar e se o banco responde ao Ping.
// Com o banco fora, devolve 503 para o balanceador tirar a instância do ar.
func health(db DBChecker, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), healthPingTimeout)
		defer cancel()

		if err := db.Ping(ctx); err != nil {
			log.ErrorContext(ctx, "health: banco não respondeu", slog.Any("error", err))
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
		log.Error("falha ao escrever a resposta JSON", slog.Any("error", err))
	}
}

// Run atende HTTP em addr até o ctx ser cancelado (por exemplo, com Ctrl+C
// ou SIGTERM). Aí para de aceitar conexões novas e espera as requisições em
// andamento terminarem, por até shutdownTimeout.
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
		// O servidor caiu sozinho (porta ocupada, por exemplo).
		return err
	case <-ctx.Done():
	}

	log.Info("desligando a API")
	// O ctx já foi cancelado; WithoutCancel mantém os valores dele, mas dá ao
	// desligamento um prazo próprio.
	shutdownCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), shutdownTimeout)
	defer cancel()
	if err := server.Shutdown(shutdownCtx); err != nil {
		return err
	}
	if err := <-serverErr; err != nil && !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	log.Info("API desligada")
	return nil
}
