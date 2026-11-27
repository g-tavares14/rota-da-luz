package httpapi

import (
	"errors"
	"log/slog"
	"net/http"
	"strconv"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// confirmCodeBody é o corpo de POST /v1/verifications/{id}/confirmation.
type confirmCodeBody struct {
	Code string `json:"code"`
}

// sessionResponse é a resposta 200 da confirmação do código e da
// renovação: o par de tokens do app, os prazos e a conta.
type sessionResponse struct {
	AccessToken      string          `json:"access_token"`
	AccessExpiresAt  time.Time       `json:"access_expires_at"`
	RefreshToken     string          `json:"refresh_token"`
	RefreshExpiresAt time.Time       `json:"refresh_expires_at"`
	Account          accountResponse `json:"account"`
}

type accountResponse struct {
	ID              string `json:"id"`
	ProfileComplete bool   `json:"profile_complete"`
}

// Mensagens da confirmação (seção 5 da especificação da verificação).
const (
	msgInvalidCode          = "Faltam números: o código tem 6."
	msgCodeExpired          = "Este código venceu. Peça um novo."
	msgCodeBlocked          = "Você errou 5 vezes. Peça um novo código."
	msgCodeReplaced         = "Você pediu um código mais novo. Use o último que chegou."
	msgCodeUsed             = "Este código já foi usado. Peça um novo."
	msgVerificationNotFound = "Peça um novo código."
)

// confirmCode atende POST /v1/verifications/{id}/confirmation: confere o
// código do app e devolve a sessão.
func confirmCode(codes Codes, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var body confirmCodeBody
		if !decodeJSONBody(w, r, log, &body) {
			return
		}
		// Um id que nem é UUID não existe no banco.
		id, err := uuid.Parse(r.PathValue("id"))
		if err != nil {
			writeConfirmCodeError(w, r, log, verification.ErrVerificationNotFound)
			return
		}

		issued, err := codes.ConfirmAppLogin(r.Context(), verification.ConfirmRequest{
			ID:        id,
			Code:      body.Code,
			IP:        clientIP(r),
			UserAgent: r.UserAgent(),
		})
		if err != nil {
			writeConfirmCodeError(w, r, log, err)
			return
		}

		writeSession(w, log, issued)
	}
}

// writeSession responde 200 com a sessão do app. Resposta com tokens não
// fica em cache nenhum.
func writeSession(w http.ResponseWriter, log *slog.Logger, issued session.Issued) {
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, log, http.StatusOK, sessionResponse{
		AccessToken:      issued.Access,
		AccessExpiresAt:  issued.AccessExpiresAt.UTC(),
		RefreshToken:     issued.Refresh,
		RefreshExpiresAt: issued.RefreshExpiresAt.UTC(),
		Account: accountResponse{
			ID:              issued.Account.ID.String(),
			ProfileComplete: issued.Account.ProfileComplete,
		},
	})
}

// writeConfirmCodeError traduz os erros da confirmação para HTTP.
func writeConfirmCodeError(w http.ResponseWriter, r *http.Request, log *slog.Logger, err error) {
	var wrong *verification.WrongCodeError
	switch {
	case errors.As(err, &wrong):
		remaining := wrong.Remaining
		writeJSON(w, log, http.StatusUnprocessableEntity, errorResponse{
			Error:             "wrong_code",
			Message:           wrongCodeMessage(remaining),
			AttemptsRemaining: &remaining,
		})
	case errors.Is(err, verification.ErrInvalidCode):
		writeJSON(w, log, http.StatusUnprocessableEntity, errorResponse{Error: "invalid_code", Message: msgInvalidCode})
	case errors.Is(err, verification.ErrCodeExpired):
		writeJSON(w, log, http.StatusGone, errorResponse{Error: "code_expired", Message: msgCodeExpired})
	case errors.Is(err, verification.ErrCodeBlocked):
		writeJSON(w, log, http.StatusGone, errorResponse{Error: "code_blocked", Message: msgCodeBlocked})
	case errors.Is(err, verification.ErrCodeReplaced):
		writeJSON(w, log, http.StatusGone, errorResponse{Error: "code_replaced", Message: msgCodeReplaced})
	case errors.Is(err, verification.ErrCodeUsed):
		writeJSON(w, log, http.StatusGone, errorResponse{Error: "code_used", Message: msgCodeUsed})
	case errors.Is(err, verification.ErrVerificationNotFound):
		writeJSON(w, log, http.StatusNotFound, errorResponse{Error: "verification_not_found", Message: msgVerificationNotFound})
	default:
		log.ErrorContext(r.Context(), "falha ao confirmar código", slog.Any("error", err))
		writeJSON(w, log, http.StatusInternalServerError, errorResponse{Error: "internal_error", Message: msgInternal})
	}
}

// wrongCodeMessage é "Código errado. Você ainda tem 3 tentativas." ou, com
// uma só, "Código errado. Você tem mais 1 tentativa."
func wrongCodeMessage(remaining int) string {
	if remaining == 1 {
		return "Código errado. Você tem mais 1 tentativa."
	}
	return "Código errado. Você ainda tem " + strconv.Itoa(remaining) + " tentativas."
}
