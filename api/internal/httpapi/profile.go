package httpapi

import (
	"errors"
	"log/slog"
	"net/http"

	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
)

// saveProfileBody é o corpo de PUT /v1/me/profile.
type saveProfileBody struct {
	FullName         string           `json:"full_name"`
	CPF              string           `json:"cpf"`
	EmergencyContact emergencyContact `json:"emergency_contact"`
	TravelMode       string           `json:"travel_mode"`
}

// msgInvalidProfile é a mensagem geral do 422 do cadastro; cada campo tem a
// sua.
const msgInvalidProfile = "Confira os campos marcados."

// profileFieldMessages são as mensagens de cada problema (tabela da seção 7
// da especificação do cadastro). O app confere antes com as mesmas.
var profileFieldMessages = map[error]string{
	profile.ErrFullNameIncomplete:     "Escreva o nome completo, como vai sair no certificado.",
	profile.ErrFullNameInvalid:        "Use só letras no nome, até 100.",
	profile.ErrCPFMissing:             "Digite o seu CPF.",
	profile.ErrCPFLength:              "O CPF tem 11 números.",
	profile.ErrCPFInvalid:             "Esse CPF não existe. Confira os números.",
	profile.ErrEmergencyNameMissing:   "Diga quem avisar numa emergência.",
	profile.ErrEmergencyNameInvalid:   "Escreva o nome e o parentesco, sem números, até 60 letras.",
	profile.ErrEmergencyPhoneMissing:  "Digite o celular do contato com o DDD.",
	profile.ErrEmergencyPhoneInvalid:  "Confira o número: o DDD e mais 9 números, começando com 9.",
	profile.ErrEmergencyPhoneAreaCode: "Esse DDD não existe. Confira os 2 primeiros números.",
	profile.ErrEmergencyPhoneOwn:      "Use o celular de outra pessoa, não o seu.",
	profile.ErrTravelModeInvalid:      "Escolha se vai a pé ou de bike.",
}

// saveProfile atende PUT /v1/me/profile: troca o perfil inteiro da conta
// dona do token de acesso, no primeiro cadastro e na edição, e responde como
// GET /v1/me. Repetir o pedido dá no mesmo. Precisa estar atrás de
// requireApp.
func saveProfile(profiles Profiles, log *slog.Logger) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var body saveProfileBody
		if !decodeJSONBody(w, r, log, &body) {
			return
		}

		owner := appSessionFrom(r.Context()).Account
		account, saved, err := profiles.SaveProfile(r.Context(), owner, profile.Input{
			FullName:         body.FullName,
			CPF:              body.CPF,
			EmergencyContact: profile.Contact(body.EmergencyContact),
			TravelMode:       profile.TravelMode(body.TravelMode),
		})

		var invalid *profile.InvalidError
		if errors.As(err, &invalid) {
			writeInvalidProfile(w, log, invalid)
			return
		}
		if err != nil {
			log.ErrorContext(r.Context(), "falha ao salvar o perfil",
				slog.String("account_id", owner.ID.String()), slog.Any("error", err))
			writeJSON(w, log, http.StatusInternalServerError, errorResponse{Error: "internal_error", Message: msgInternal})
			return
		}
		writeMe(w, log, account, &saved)
	}
}

// writeInvalidProfile responde 422 com uma mensagem por campo errado.
func writeInvalidProfile(w http.ResponseWriter, log *slog.Logger, invalid *profile.InvalidError) {
	fields := make(map[string]string, len(invalid.Fields))
	for field, problem := range invalid.Fields {
		fields[string(field)] = profileFieldMessages[problem]
	}
	writeJSON(w, log, http.StatusUnprocessableEntity, errorResponse{
		Error:   "invalid_profile",
		Message: msgInvalidProfile,
		Fields:  fields,
	})
}
