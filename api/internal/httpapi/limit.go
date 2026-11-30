package httpapi

import (
	"log/slog"
	"net/http"
	"strconv"
)

// maxInFlight é quantos pedidos a API atende ao mesmo tempo em cada
// instância. Passou disso, responde 503 na hora em vez de deixar os pedidos
// fazerem fila sem fim esperando o banco.
const maxInFlight = 512

// overloadRetryAfter é quantos segundos o app espera antes de tentar de novo
// quando a API está cheia. O app ainda soma a espera aleatória dele.
const overloadRetryAfter = 5

// msgOverloaded é a mensagem do 503 de sobrecarga.
const msgOverloaded = "Muita gente usando agora. Tentamos de novo daqui a pouco."

// limitInFlight deixa no máximo limit pedidos rodando ao mesmo tempo em
// next. O pedido que chega com tudo ocupado recebe 503 com Retry-After, sem
// esperar vaga.
func limitInFlight(limit int, log *slog.Logger, next http.Handler) http.Handler {
	slots := make(chan struct{}, limit)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		select {
		case slots <- struct{}{}:
			defer func() { <-slots }()
			next.ServeHTTP(w, r)
		default:
			w.Header().Set("Retry-After", strconv.Itoa(overloadRetryAfter))
			writeJSON(w, log, http.StatusServiceUnavailable, errorResponse{Error: "overloaded", Message: msgOverloaded})
		}
	})
}
