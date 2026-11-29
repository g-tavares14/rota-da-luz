package httpapi

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// Profiles é o que as rotas do perfil precisam do serviço do cadastro. O
// *profile.Service cumpre esta interface; nos testes entra um falso.
type Profiles interface {
	ProfileByAccount(ctx context.Context, accountID uuid.UUID) (profile.Profile, error)
	SaveProfile(ctx context.Context, account session.AccountDetails, in profile.Input) (session.AccountDetails, profile.Profile, error)
}

// meResponse é a conta do app com o perfil do cadastro. Profile é null
// enquanto a conta não tem perfil.
type meResponse struct {
	Account meAccount  `json:"account"`
	Profile *meProfile `json:"profile"`
}

// meAccount é a conta do app. Phone (em E.164) ou Email vem null: a conta
// nasce do destino que recebeu o código.
type meAccount struct {
	ID              string  `json:"id"`
	Phone           *string `json:"phone"`
	Email           *string `json:"email"`
	ProfileComplete bool    `json:"profile_complete"`
}

// meProfile é o perfil com o CPF inteiro. Só o dono da conta pode receber
// esta resposta (decisão 0019).
type meProfile struct {
	FullName         string           `json:"full_name"`
	CPF              string           `json:"cpf"`
	CPFMasked        string           `json:"cpf_masked"`
	EmergencyContact emergencyContact `json:"emergency_contact"`
	TravelMode       string           `json:"travel_mode"`
	UpdatedAt        time.Time        `json:"updated_at"`
}

type emergencyContact struct {
	Name  string `json:"name"`
	Phone string `json:"phone"`
}

// me atende GET /v1/me: devolve a conta dona do token de acesso, com o
// perfil. Precisa estar atrás de requireApp.
func me(profiles Profiles, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		account := appSessionFrom(r.Context()).Account
		if !account.ProfileComplete {
			writeMe(w, log, account, nil)
			return
		}

		p, err := profiles.ProfileByAccount(r.Context(), account.ID)
		if errors.Is(err, profile.ErrNotFound) {
			writeMe(w, log, account, nil)
			return
		}
		if err != nil {
			log.ErrorContext(r.Context(), "falha ao ler o perfil",
				slog.String("account_id", account.ID.String()), slog.Any("error", err))
			writeJSON(w, log, http.StatusInternalServerError, errorResponse{Error: "internal_error", Message: msgInternal})
			return
		}
		writeMe(w, log, account, &p)
	}
}

// writeMe responde 200 com a conta e o perfil, que pode ser nil. Dados da
// pessoa não ficam em cache nenhum.
func writeMe(w http.ResponseWriter, log *slog.Logger, account session.AccountDetails, p *profile.Profile) {
	body := meResponse{Account: meAccount{
		ID:              account.ID.String(),
		Phone:           nullable(account.Phone),
		Email:           nullable(account.Email),
		ProfileComplete: account.ProfileComplete,
	}}
	if p != nil {
		body.Profile = &meProfile{
			FullName:         p.FullName,
			CPF:              p.CPF,
			CPFMasked:        p.CPFMasked,
			EmergencyContact: emergencyContact(p.EmergencyContact),
			TravelMode:       string(p.TravelMode),
			UpdatedAt:        p.UpdatedAt.UTC(),
		}
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, log, http.StatusOK, body)
}

// nullable devolve nil para texto vazio, que vira null no JSON.
func nullable(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}
