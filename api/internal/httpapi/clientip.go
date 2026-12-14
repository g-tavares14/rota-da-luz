package httpapi

import (
	"context"

	"net/http"
	"net/netip"
	"strings"
)

// Option ajusta o roteador montado por NewRouter.
type Option func(*routerOptions)

type routerOptions struct {
	sos             *sosAPI
	panel           *panelAPI
	stamps          *stampEndpoint
	certificates    *certificateAPI
	trustedProxies  []netip.Prefix
	maxInFlight     int
	maxSendInFlight int
	maxMapInFlight  int
	routeMap        RouteMap
}

// WithTrustedProxies diz quais conexões vêm dos proxies da frente (o
// balanceador). Só delas a API lê o X-Forwarded-For (decisão 0023).
func WithTrustedProxies(proxies []netip.Prefix) Option {
	return func(o *routerOptions) { o.trustedProxies = proxies }
}

// withLimits ajusta os limites de concorrência nos testes.
func withLimits(fast, send int) Option {
	return func(o *routerOptions) {
		o.maxInFlight = fast
		o.maxSendInFlight = send
	}
}

// withMapLimit ajusta o limite de downloads do mapa nos testes.
func withMapLimit(limit int) Option {
	return func(o *routerOptions) { o.maxMapInFlight = limit }
}

// clientIPKey guarda no contexto o IP resolvido por resolveClientIP.
type clientIPKey struct{}

// resolveClientIP descobre o IP de quem fez o pedido antes das rotas, e o
// deixa no contexto para clientIP.
func resolveClientIP(trusted []netip.Prefix, next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ip := realIP(r.RemoteAddr, r.Header.Values("X-Forwarded-For"), trusted)
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), clientIPKey{}, ip)))
	})
}

// realIP devolve o IP de quem fez o pedido. Sem proxy confiável na frente,
// é o endereço da conexão. Quando a conexão vem de um proxy de trusted, lê o
// X-Forwarded-For da direita para a esquerda e devolve o primeiro endereço
// que não é de proxy: cada proxy acrescenta à direita quem falou com ele, e
// o que está à esquerda disso quem mandou foi o próprio cliente, que pode
// inventar. Um item que não é IP para a leitura no último proxy.
func realIP(remoteAddr string, forwardedFor []string, trusted []netip.Prefix) netip.Addr {
	addrPort, err := netip.ParseAddrPort(remoteAddr)
	if err != nil {
		return netip.IPv6Unspecified()
	}
	addr := addrPort.Addr().Unmap().WithZone("")
	if !isTrusted(addr, trusted) {
		return addr
	}

	hops := strings.Split(strings.Join(forwardedFor, ","), ",")
	for i := len(hops) - 1; i >= 0; i-- {
		hop := strings.TrimSpace(hops[i])
		if hop == "" {
			continue
		}
		hopAddr, err := netip.ParseAddr(hop)
		if err != nil {
			return addr
		}
		addr = hopAddr.Unmap().WithZone("")
		if !isTrusted(addr, trusted) {
			return addr
		}
	}
	// Todos eram proxies: vale o mais distante.
	return addr
}

func isTrusted(addr netip.Addr, trusted []netip.Prefix) bool {
	for _, p := range trusted {
		if p.Contains(addr) {
			return true
		}
	}
	return false
}

// ipv6ClientBits é o tamanho da rede IPv6 que conta como um cliente só.
// Provedores e servidores entregam um /64 inteiro para cada cliente, e
// trocar de endereço dentro dele é trivial.
const ipv6ClientBits = 64

// clientIP devolve o IP de quem fez o pedido, para os limites por IP. Em
// IPv6 devolve o começo do /64 (2001:db8:1:2::), assim o limite vale para a
// rede do cliente e não para cada endereço.
//
// O IP vem de resolveClientIP, que só aceita o X-Forwarded-For de um proxy
// confiável. Fora dele (um handler chamado direto), vale o endereço da
// conexão.
func clientIP(r *http.Request) netip.Addr {
	addr, ok := r.Context().Value(clientIPKey{}).(netip.Addr)
	if !ok {
		addr = realIP(r.RemoteAddr, nil, nil)
	}
	if addr.Is6() {
		if network, err := addr.Prefix(ipv6ClientBits); err == nil {
			return network.Addr()
		}
	}
	return addr
}
