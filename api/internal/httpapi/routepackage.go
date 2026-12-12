package httpapi

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strconv"
	"strings"

	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

// RoutePackages é o que a rota do pacote offline precisa: o pacote da versão
// atual, já montado. O *route.Packages cumpre esta interface; nos testes
// entra um falso.
type RoutePackages interface {
	Current(ctx context.Context) (*route.BuiltPackage, error)
}

// msgRouteNotFound é a mensagem do 404 quando o banco ainda não tem a rota.
const msgRouteNotFound = "O pacote da rota ainda não está disponível. Tente de novo mais tarde."

// routePackage atende GET /v1/route/package
// (docs/pacote-offline/README.md, seções 1 e 2). Não precisa de login: a
// rota é pública. Com If-None-Match igual ao ETag, responde 304 sem corpo;
// senão, o pacote com gzip quando o app aceita.
func routePackage(packages RoutePackages, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		pkg, err := packages.Current(r.Context())
		if errors.Is(err, route.ErrRouteNotFound) {
			writeError(w, log, http.StatusNotFound, "route_not_found", msgRouteNotFound)
			return
		}
		if err != nil {
			writeInternalError(w, r, log, "falha ao montar o pacote offline", err)
			return
		}

		h := w.Header()
		h.Set("ETag", pkg.ETag)
		// Pode ser guardado, mas sempre confere a versão antes de usar.
		h.Set("Cache-Control", "public, no-cache")
		h.Set("Vary", "Accept-Encoding")
		if etagMatches(r.Header.Values("If-None-Match"), pkg.ETag) {
			w.WriteHeader(http.StatusNotModified)
			return
		}

		body := pkg.JSON
		if acceptsGzip(r.Header.Values("Accept-Encoding")) {
			h.Set("Content-Encoding", "gzip")
			body = pkg.Gzip
		}
		h.Set("Content-Type", "application/json; charset=utf-8")
		h.Set("Content-Length", strconv.Itoa(len(body)))
		w.WriteHeader(http.StatusOK)
		if r.Method == http.MethodHead {
			// HEAD leva os mesmos cabeçalhos, sem corpo.
			return
		}
		if _, err := w.Write(body); err != nil {
			// O app caiu no meio do download; ele fica com o pacote anterior.
			log.DebugContext(r.Context(), "pacote offline não chegou inteiro", slog.Any("error", err))
		}
	}
}

// etagMatches diz se algum ETag do If-None-Match bate com etag pela
// comparação fraca (RFC 9110, seção 13.1.2): W/ não conta. "*" bate sempre.
func etagMatches(ifNoneMatch []string, etag string) bool {
	want := strings.TrimPrefix(etag, "W/")
	for _, value := range ifNoneMatch {
		for tag := range strings.SplitSeq(value, ",") {
			tag = strings.TrimSpace(tag)
			if tag == "*" || strings.TrimPrefix(tag, "W/") == want {
				return true
			}
		}
	}
	return false
}

// acceptsGzip diz se o Accept-Encoding aceita gzip: "gzip", "x-gzip" ou
// "*", sem q=0.
func acceptsGzip(acceptEncoding []string) bool {
	for _, value := range acceptEncoding {
		for part := range strings.SplitSeq(value, ",") {
			coding, params, _ := strings.Cut(part, ";")
			coding = strings.ToLower(strings.TrimSpace(coding))
			if coding != "gzip" && coding != "x-gzip" && coding != "*" {
				continue
			}
			if !refusedByQuality(params) {
				return true
			}
		}
	}
	return false
}

// refusedByQuality diz se os parâmetros trazem q=0 (recusa explícita).
func refusedByQuality(params string) bool {
	for param := range strings.SplitSeq(params, ";") {
		name, value, ok := strings.Cut(strings.TrimSpace(param), "=")
		if !ok || !strings.EqualFold(strings.TrimSpace(name), "q") {
			continue
		}
		q, err := strconv.ParseFloat(strings.TrimSpace(value), 64)
		return err == nil && q == 0
	}
	return false
}
