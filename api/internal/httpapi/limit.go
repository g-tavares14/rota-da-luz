package httpapi

import (
	"log/slog"
	"net/http"
	"strconv"
)

// Limites de pedidos ao mesmo tempo por instância. Passou disso, a API
// responde 503 na hora em vez de deixar os pedidos fazerem fila sem fim
// esperando o banco ou o provedor de envio.
const (
	// maxInFlight limita as rotas rápidas (/v1/me, sessões, perfil,
	// confirmação).
	maxInFlight = 512
	// maxSendInFlight limita POST /v1/verifications à parte: o envio de SMS
	// ou e-mail pode esperar até 10 s pelo provedor externo, e lentidão nele
	// não pode derrubar a renovação de sessão nem o perfil.
	maxSendInFlight = 64
	// maxMapInFlight limita os downloads do mapa offline (GET
	// /v1/route/map): numa rede lenta, cada um fica minutos aberto e não
	// pode ocupar as vagas das rotas rápidas.
	maxMapInFlight = 64
)

// overloadRetryAfter é quantos segundos o app espera antes de tentar de novo
// quando a API está cheia. O app ainda soma a espera aleatória dele.
const overloadRetryAfter = 5

// msgOverloaded é a mensagem do 503 de sobrecarga.
const msgOverloaded = "Muita gente usando agora. Tentamos de novo daqui a pouco."

// concurrencyLimiter limita quantos pedidos rodam ao mesmo tempo num grupo de
// rotas.
type concurrencyLimiter struct {
	slots chan struct{}
	log   *slog.Logger
}

func newLimiter(limit int, log *slog.Logger) *concurrencyLimiter {
	return &concurrencyLimiter{slots: make(chan struct{}, limit), log: log}
}

func (l *concurrencyLimiter) wrap(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		select {
		case l.slots <- struct{}{}:
			defer func() { <-l.slots }()
			next(w, r)
		default:
			w.Header().Set("Retry-After", strconv.Itoa(overloadRetryAfter))
			writeJSON(w, l.log, http.StatusServiceUnavailable, errorResponse{Error: "overloaded", Message: msgOverloaded})
		}
	}
}

// limitInFlight deixa no máximo limit pedidos rodando ao mesmo tempo em
// next. O pedido que chega com tudo ocupado recebe 503 com Retry-After, sem
// esperar vaga.
func limitInFlight(limit int, log *slog.Logger, next http.Handler) http.Handler {
	return newLimiter(limit, log).wrap(next.ServeHTTP)
}
