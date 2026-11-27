package httpapi

import (
	"log/slog"
	"net/http"
)

// meResponse é a resposta 200 de GET /v1/me. O perfil (cadastro) entra aqui
// ao lado de account quando existir.
type meResponse struct {
	Account meAccount `json:"account"`
}

// meAccount é a conta do app. Phone (em E.164) ou Email vem null: a conta
// nasce do destino que recebeu o código.
type meAccount struct {
	ID              string  `json:"id"`
	Phone           *string `json:"phone"`
	Email           *string `json:"email"`
	ProfileComplete bool    `json:"profile_complete"`
}

// me atende GET /v1/me: devolve a conta dona do token de acesso. Precisa
// estar atrás de requireApp.
func me(log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		account := appSessionFrom(r.Context()).Account
		// Dados da pessoa não ficam em cache nenhum.
		w.Header().Set("Cache-Control", "no-store")
		writeJSON(w, log, http.StatusOK, meResponse{Account: meAccount{
			ID:              account.ID.String(),
			Phone:           nullable(account.Phone),
			Email:           nullable(account.Email),
			ProfileComplete: account.ProfileComplete,
		}})
	}
}

// nullable devolve nil para texto vazio, que vira null no JSON.
func nullable(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}
