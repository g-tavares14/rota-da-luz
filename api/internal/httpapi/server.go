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

// Tempos e tamanhos do servidor. Sem prazo para ler o corpo e para
// escrever, um cliente que manda um byte por minuto segura a conexão e a
// goroutine para sempre (slowloris).
const (
	healthPingTimeout = 2 * time.Second
	readHeaderTimeout = 5 * time.Second
	// readTimeout é o prazo para ler o pedido inteiro, cabeçalhos e corpo.
	readTimeout = 15 * time.Second
	// writeTimeout vai da leitura dos cabeçalhos até o fim da resposta. É
	// maior que o pedido mais lento: o envio do código espera até 10 s pelo
	// provedor e mais 5 s pela gravação do resultado.
	writeTimeout = 20 * time.Second
	// idleTimeout fecha a conexão parada entre dois pedidos.
	idleTimeout = 60 * time.Second
	// maxHeaderBytes limita os cabeçalhos; o maior que o app manda é o
	// Authorization, com menos de 100 bytes.
	maxHeaderBytes  = 16 << 10
	shutdownTimeout = 10 * time.Second
)

// NewRouter monta todas as rotas da API, com uma linha de registro por
// pedido (logRequests). O pacote offline (GET /v1/route/package) é público e
// fica no mesmo limite das rotas rápidas; o mapa offline (GET /v1/route/map),
// também público, tem limite próprio de downloads. Cada rota /v1 passa pelo limite de pedidos ao mesmo
// tempo depois do casamento no ServeMux, assim o registro mostra a rota real
// mesmo nos 503 de sobrecarga. O envio de códigos tem limite próprio para
// lentidão do provedor de SMS/SMTP não travar sessões nem perfil; /health
// (e a futura rota de SOS) ficam fora do corte. Antes de tudo,
// resolveClientIP descobre o IP de quem pediu (decisão 0023).
func NewRouter(db DBChecker, codes Codes, sessions AppSessions, profiles Profiles, packages RoutePackages, log *slog.Logger, opts ...Option) http.Handler {
	o := routerOptions{
		maxInFlight:     maxInFlight,
		maxSendInFlight: maxSendInFlight,
		maxMapInFlight:  maxMapInFlight,
	}
	for _, opt := range opts {
		opt(&o)
	}
	fast := newLimiter(o.maxInFlight, log)
	send := newLimiter(o.maxSendInFlight, log)
	maps := newLimiter(o.maxMapInFlight, log)

	mux := http.NewServeMux()
	if o.sos != nil {
		o.sos.register(mux, sessions)
	}
	if o.panel != nil {
		o.panel.register(mux, fast)
	}
	if o.certificates != nil {
		o.certificates.register(mux, fast, sessions, o.panel, log)
	}
	if o.stamps != nil {
		mux.HandleFunc("POST /v1/stamps", fast.wrap(requireApp(sessions, log, o.stamps.handler(log, false, false))))
		mux.HandleFunc("POST /v1/outbox", fast.wrap(requireApp(sessions, log, o.stamps.handler(log, true, o.certificates != nil))))
		mux.HandleFunc("POST /v1/walks/{id}/end", fast.wrap(requireApp(sessions, log, o.stamps.endWalk(log))))
	}
	mux.HandleFunc("GET /health", health(db, log))
	mux.HandleFunc("POST /v1/verifications", send.wrap(requestCode(codes, log)))
	mux.HandleFunc("POST /v1/verifications/{id}/confirmation", fast.wrap(confirmCode(codes, log)))
	mux.HandleFunc("POST /v1/sessions/refresh", fast.wrap(refreshSession(sessions, log)))
	mux.HandleFunc("DELETE /v1/sessions/current", fast.wrap(requireApp(sessions, log, logout(sessions, log))))
	mux.HandleFunc("GET /v1/me", fast.wrap(requireApp(sessions, log, me(profiles, log))))
	mux.HandleFunc("PUT /v1/me/profile", fast.wrap(requireApp(sessions, log, saveProfile(profiles, log))))
	mux.HandleFunc("GET /v1/route/package", fast.wrap(routePackage(packages, log)))
	mux.HandleFunc("GET /v1/route/map", maps.wrap(routeMap(o.routeMap, log)))
	return resolveClientIP(o.trustedProxies, logRequests(log, mux))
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

func writeError(w http.ResponseWriter, log *slog.Logger, status int, code, message string) {
	writeJSON(w, log, status, errorResponse{Error: code, Message: message})
}

func writeInternalError(w http.ResponseWriter, r *http.Request, log *slog.Logger, msg string, err error, attrs ...any) {
	attrs = append(attrs, slog.Any("error", err))
	log.ErrorContext(r.Context(), msg, attrs...)
	writeError(w, log, http.StatusInternalServerError, "internal_error", msgInternal)
}

type mappedError struct {
	target  error
	status  int
	code    string
	message string
}

func writeMappedError(w http.ResponseWriter, log *slog.Logger, err error, table []mappedError) bool {
	for _, entry := range table {
		if errors.Is(err, entry.target) {
			writeError(w, log, entry.status, entry.code, entry.message)
			return true
		}
	}
	return false
}

// Run atende HTTP em addr até o ctx ser cancelado (por exemplo, com Ctrl+C
// ou SIGTERM). Aí para de aceitar conexões novas e espera as requisições em
// andamento terminarem, por até shutdownTimeout.
func Run(ctx context.Context, addr string, handler http.Handler, log *slog.Logger) error {
	server := newServer(addr, handler, log)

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

// newServer monta o servidor HTTP com os prazos e limites acima.
func newServer(addr string, handler http.Handler, log *slog.Logger) *http.Server {
	return &http.Server{
		Addr:              addr,
		Handler:           handler,
		ReadHeaderTimeout: readHeaderTimeout,
		ReadTimeout:       readTimeout,
		WriteTimeout:      writeTimeout,
		IdleTimeout:       idleTimeout,
		MaxHeaderBytes:    maxHeaderBytes,
		ErrorLog:          slog.NewLogLogger(log.Handler(), slog.LevelError),
	}
}
