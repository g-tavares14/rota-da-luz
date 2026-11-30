package httpapi

import (
	"log/slog"
	"net/http"
	"net/netip"
	"time"
)

// Tamanho da rede que aparece no registro de cada pedido. O IP é dado
// pessoal (decisão 0016): o registro guarda só a rede, que basta para ver
// de onde vem um ataque.
const (
	logIPv4Bits = 24
	logIPv6Bits = 48
)

// statusRecorder guarda o status que a rota respondeu.
type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (s *statusRecorder) WriteHeader(status int) {
	s.status = status
	s.ResponseWriter.WriteHeader(status)
}

func (s *statusRecorder) Write(b []byte) (int, error) {
	if s.status == 0 {
		s.status = http.StatusOK
	}
	return s.ResponseWriter.Write(b)
}

// Unwrap deixa o http.ResponseController chegar no ResponseWriter de
// verdade.
func (s *statusRecorder) Unwrap() http.ResponseWriter { return s.ResponseWriter }

// logRequests escreve uma linha por pedido: rota, status, duração e a rede
// de onde veio. Nunca o corpo, o token, o caminho com ids ou o destino do
// código. O /health fica de fora: o balanceador chama a cada poucos
// segundos. Com estas linhas dá para ver um pico de 401, 422 ou 429 numa
// rota, sinal de força bruta ou de abuso dos códigos.
func logRequests(log *slog.Logger, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/health" {
			next.ServeHTTP(w, r)
			return
		}

		start := time.Now()
		rec := &statusRecorder{ResponseWriter: w}
		next.ServeHTTP(rec, r)

		// O ServeMux preenche r.Pattern com a rota que atendeu
		// ("POST /v1/verifications/{id}/confirmation"), sem o id.
		route := r.Pattern
		if route == "" {
			route = "sem rota"
		}
		status := rec.status
		if status == 0 {
			status = http.StatusOK
		}
		level := slog.LevelInfo
		switch {
		case status == http.StatusServiceUnavailable:
			// 503 é sobrecarga ou provedor externo fora: aviso, para não
			// esconder erros 500 internos no meio de uma rajada.
			level = slog.LevelWarn
		case status >= http.StatusInternalServerError:
			level = slog.LevelError
		}
		log.LogAttrs(r.Context(), level, "pedido",
			slog.String("method", r.Method),
			slog.String("route", route),
			slog.Int("status", status),
			slog.Int64("duration_ms", time.Since(start).Milliseconds()),
			slog.String("network", logNetwork(clientIP(r))),
		)
	})
}

// logNetwork devolve a rede do IP do cliente: 203.0.113.0/24 ou
// 2001:db8:1::/48. O IP vem de clientIP, já com o X-Forwarded-For dos
// proxies confiáveis; senão o registro mostraria só a rede do balanceador.
func logNetwork(addr netip.Addr) string {
	if !addr.IsValid() || addr.IsUnspecified() {
		return "desconhecida"
	}
	bits := logIPv4Bits
	if addr.Is6() {
		bits = logIPv6Bits
	}
	network, err := addr.Prefix(bits)
	if err != nil {
		return "desconhecida"
	}
	return network.String()
}
