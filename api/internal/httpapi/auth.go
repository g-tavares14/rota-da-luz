package httpapi

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"strings"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// AppSessions é o que as rotas das sessões do app precisam: conferir o
// token de acesso, renovar e sair. O *session.Service cumpre esta
// interface; nos testes entra um falso.
type AppSessions interface {
	AppSessionByAccessHash(ctx context.Context, accessHash []byte) (session.Current, error)
	Refresh(ctx context.Context, refreshToken string) (session.Issued, error)
	Logout(ctx context.Context, current session.Current) error
}

// msgUnauthorized é a mensagem do 401 das rotas protegidas (seção 7 da
// especificação da sessão).
const msgUnauthorized = "Entre de novo para continuar."

// appSessionKey guarda a sessão do app no contexto do pedido.
type appSessionKey struct{}

// requireApp protege uma rota do app: só chama next com um token de acesso
// válido em Authorization: Bearer, e põe a sessão no contexto (veja
// appSessionFrom). Sem token, ou com um vencido, revogado, de outro tipo ou
// desconhecido, responde sempre o mesmo 401.
//
// Uma falha do banco responde 500, não 401: o app só sai da conta quando a
// API diz que a sessão acabou (seção 3.4).
func requireApp(sessions AppSessions, log *slog.Logger, next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		token, ok := bearerToken(r)
		if !ok || !session.ValidAccessToken(token) {
			writeUnauthorized(w, log)
			return
		}

		current, err := sessions.AppSessionByAccessHash(r.Context(), session.Hash(token))
		if errors.Is(err, session.ErrNotFound) {
			writeUnauthorized(w, log)
			return
		}
		if err != nil {
			log.ErrorContext(r.Context(), "falha ao conferir a sessão", slog.Any("error", err))
			writeJSON(w, log, http.StatusInternalServerError, errorResponse{Error: "internal_error", Message: msgInternal})
			return
		}

		next(w, r.WithContext(context.WithValue(r.Context(), appSessionKey{}, current)))
	}
}

// appSessionFrom devolve a sessão que requireApp pôs no contexto. Só vale
// dentro de uma rota protegida por ele.
func appSessionFrom(ctx context.Context) session.Current {
	current, _ := ctx.Value(appSessionKey{}).(session.Current)
	return current
}

// bearerToken lê o token de "Authorization: Bearer <token>". O nome do
// esquema não diferencia maiúsculas (RFC 9110, seção 11.1).
func bearerToken(r *http.Request) (string, bool) {
	scheme, token, ok := strings.Cut(r.Header.Get("Authorization"), " ")
	if !ok || !strings.EqualFold(scheme, "Bearer") {
		return "", false
	}
	token = strings.TrimSpace(token)
	return token, token != ""
}

func writeUnauthorized(w http.ResponseWriter, log *slog.Logger) {
	w.Header().Set("WWW-Authenticate", "Bearer")
	writeJSON(w, log, http.StatusUnauthorized, errorResponse{Error: "unauthorized", Message: msgUnauthorized})
}
