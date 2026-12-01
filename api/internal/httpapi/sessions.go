package httpapi

import (
	"log/slog"
	"net/http"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// refreshSessionBody é o corpo de POST /v1/sessions/refresh.
type refreshSessionBody struct {
	RefreshToken string `json:"refresh_token"`
}

// msgSessionEnded é a mensagem dos três 401 da renovação: para a pessoa,
// tanto faz qual foi (seção 7 da especificação da sessão).
const msgSessionEnded = "Sua sessão terminou. Entre de novo com o código."

// refreshSession atende POST /v1/sessions/refresh: troca o token de
// renovação por um par novo. Não pede o token de acesso, que pode já ter
// vencido.
func refreshSession(sessions AppSessions, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var body refreshSessionBody
		if !decodeJSONBody(w, r, log, &body) {
			return
		}

		issued, err := sessions.Refresh(r.Context(), body.RefreshToken)
		if err != nil {
			writeRefreshError(w, r, log, err)
			return
		}
		writeSession(w, log, issued)
	}
}

var refreshErrors = []mappedError{
	{session.ErrInvalidRefreshToken, http.StatusUnauthorized, "invalid_refresh_token", msgSessionEnded},
	{session.ErrSessionExpired, http.StatusUnauthorized, "session_expired", msgSessionEnded},
	{session.ErrSessionRevoked, http.StatusUnauthorized, "session_revoked", msgSessionEnded},
}

// writeRefreshError traduz os erros da renovação para HTTP. Uma falha do
// banco responde 500, não 401: o app só sai da conta quando a API diz que a
// sessão acabou (seção 3.4).
func writeRefreshError(w http.ResponseWriter, r *http.Request, log *slog.Logger, err error) {
	if writeMappedError(w, log, err, refreshErrors) {
		return
	}
	writeInternalError(w, r, log, "falha ao renovar a sessão", err)
}

// logout atende DELETE /v1/sessions/current: encerra a sessão dona do token
// de acesso e responde 204, sem corpo. Precisa estar atrás de requireApp.
//
// O app apaga os tokens mesmo que este pedido falhe por falta de rede
// (seção 3.6); se a revogação não chega, a sessão vence sozinha.
func logout(sessions AppSessions, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := sessions.Logout(r.Context(), appSessionFrom(r.Context())); err != nil {
			writeInternalError(w, r, log, "falha ao encerrar a sessão", err)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	}
}
