package httpapi

import (
	"bytes"
	"errors"
	"log/slog"
	"maps"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// profileBody é o pedido do exemplo da especificação.
const profileBody = `{
	"full_name": "Ana Paula Ribeiro",
	"cpf": "529.982.247-25",
	"emergency_contact": { "name": "Marcos (irmão)", "phone": "(12) 99876-5432" },
	"travel_mode": "walk"
}`

// profileOwner é a conta de quem faz os pedidos dos testes.
var profileOwner = session.Account{ID: uuid.NewV4(), Phone: "+5512991234567"}

// putProfile faz o PUT com um token de acesso válido da profileOwner.
func putProfile(t *testing.T, profiles Profiles, log *slog.Logger, contentType, body string) *httptest.ResponseRecorder {
	t.Helper()
	sessions := &fakeSessions{current: session.Current{ID: uuid.NewV4(), Account: profileOwner}}
	router := NewRouter(fakeDB{}, nil, sessions, profiles, nil, log)
	req := httptest.NewRequest(http.MethodPut, "/v1/me/profile", strings.NewReader(body))
	req.Header.Set("Content-Type", contentType)
	req.Header.Set("Authorization", "Bearer "+testTokens(t).Access)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestSaveProfileOK(t *testing.T) {
	profiles := &fakeProfiles{profile: testProfile}
	rec := putProfile(t, profiles, discardLog, "application/json; charset=utf-8", profileBody)
	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, esperado 200; corpo: %s", rec.Code, rec.Body)
	}
	if got := rec.Header().Get("Cache-Control"); got != "no-store" {
		t.Errorf("Cache-Control = %q, esperado no-store", got)
	}

	wantInput := profile.Input{
		FullName:         "Ana Paula Ribeiro",
		CPF:              "529.982.247-25",
		EmergencyContact: profile.Contact{Name: "Marcos (irmão)", Phone: "(12) 99876-5432"},
		TravelMode:       profile.TravelWalk,
	}
	if profiles.gotInput != wantInput {
		t.Errorf("cadastro = %+v, esperado %+v", profiles.gotInput, wantInput)
	}
	// A conta vem do token, nunca do corpo do pedido.
	if profiles.gotSaveOwner != profileOwner {
		t.Errorf("salvou na conta %+v, esperado %+v", profiles.gotSaveOwner, profileOwner)
	}

	want := map[string]any{
		"account": map[string]any{
			"id":               profileOwner.ID.String(),
			"phone":            "+5512991234567",
			"email":            nil,
			"profile_complete": true,
		},
		"profile": testProfileJSON,
	}
	if body := decode[map[string]any](t, rec); !reflect.DeepEqual(body, want) {
		t.Errorf("corpo = %v, esperado %v", body, want)
	}
}

func TestSaveProfileInvalidFields(t *testing.T) {
	// A tabela da seção 7 da especificação do cadastro, com as mensagens
	// escritas de novo: elas são o que a pessoa lê.
	for _, tc := range []struct {
		field   profile.Field
		problem error
		want    string
	}{
		{profile.FieldFullName, profile.ErrFullNameIncomplete, "Escreva o nome completo, como vai sair no certificado."},
		{profile.FieldFullName, profile.ErrFullNameInvalid, "Use só letras no nome, até 100."},
		{profile.FieldCPF, profile.ErrCPFMissing, "Digite o seu CPF."},
		{profile.FieldCPF, profile.ErrCPFLength, "O CPF tem 11 números."},
		{profile.FieldCPF, profile.ErrCPFInvalid, "Esse CPF não existe. Confira os números."},
		{profile.FieldEmergencyName, profile.ErrEmergencyNameMissing, "Diga quem avisar numa emergência."},
		{profile.FieldEmergencyName, profile.ErrEmergencyNameInvalid, "Escreva o nome e o parentesco, sem números, até 60 letras."},
		{profile.FieldEmergencyPhone, profile.ErrEmergencyPhoneMissing, "Digite o celular do contato com o DDD."},
		{profile.FieldEmergencyPhone, profile.ErrEmergencyPhoneInvalid, "Confira o número: o DDD e mais 9 números, começando com 9."},
		{profile.FieldEmergencyPhone, profile.ErrEmergencyPhoneAreaCode, "Esse DDD não existe. Confira os 2 primeiros números."},
		{profile.FieldEmergencyPhone, profile.ErrEmergencyPhoneOwn, "Use o celular de outra pessoa, não o seu."},
		{profile.FieldTravelMode, profile.ErrTravelModeInvalid, "Escolha se vai a pé ou de bike."},
	} {
		t.Run(tc.problem.Error(), func(t *testing.T) {
			profiles := &fakeProfiles{err: &profile.InvalidError{Fields: map[profile.Field]error{tc.field: tc.problem}}}
			rec := putProfile(t, profiles, discardLog, "application/json", profileBody)
			if rec.Code != http.StatusUnprocessableEntity {
				t.Fatalf("status = %d, esperado 422; corpo: %s", rec.Code, rec.Body)
			}
			body := decode[errorResponse](t, rec)
			if body.Error != "invalid_profile" || body.Message != "Confira os campos marcados." {
				t.Errorf("erro = %q, %q; esperado invalid_profile", body.Error, body.Message)
			}
			if want := map[string]string{string(tc.field): tc.want}; !maps.Equal(body.Fields, want) {
				t.Errorf("fields = %v, esperado %v", body.Fields, want)
			}
		})
	}
}

func TestSaveProfileManyInvalidFields(t *testing.T) {
	profiles := &fakeProfiles{err: &profile.InvalidError{Fields: map[profile.Field]error{
		profile.FieldFullName:       profile.ErrFullNameIncomplete,
		profile.FieldCPF:            profile.ErrCPFInvalid,
		profile.FieldEmergencyPhone: profile.ErrEmergencyPhoneOwn,
	}}}
	rec := putProfile(t, profiles, discardLog, "application/json", profileBody)
	want := map[string]any{
		"error":   "invalid_profile",
		"message": "Confira os campos marcados.",
		"fields": map[string]any{
			"full_name":               "Escreva o nome completo, como vai sair no certificado.",
			"cpf":                     "Esse CPF não existe. Confira os números.",
			"emergency_contact.phone": "Use o celular de outra pessoa, não o seu.",
		},
	}
	if body := decode[map[string]any](t, rec); !reflect.DeepEqual(body, want) {
		t.Errorf("corpo = %v, esperado %v", body, want)
	}
}

func TestSaveProfileRejectsRequest(t *testing.T) {
	for _, tc := range []struct {
		name        string
		contentType string
		body        string
		wantStatus  int
		wantError   string
	}{
		{"JSON quebrado", "application/json", `{"full_name":`, http.StatusBadRequest, "invalid_request"},
		{"CPF como número", "application/json", `{"cpf":52998224725}`, http.StatusBadRequest, "invalid_request"},
		{"corpo grande demais", "application/json", `{"full_name":"` + strings.Repeat("a", maxRequestBody) + `"}`, http.StatusBadRequest, "invalid_request"},
		{"formulário", "application/x-www-form-urlencoded", "full_name=Ana", http.StatusUnsupportedMediaType, "unsupported_media_type"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			profiles := &fakeProfiles{}
			rec := putProfile(t, profiles, discardLog, tc.contentType, tc.body)
			if rec.Code != tc.wantStatus {
				t.Fatalf("status = %d, esperado %d; corpo: %s", rec.Code, tc.wantStatus, rec.Body)
			}
			if body := decode[errorResponse](t, rec); body.Error != tc.wantError {
				t.Errorf("error = %q, esperado %q", body.Error, tc.wantError)
			}
			if profiles.saves != 0 {
				t.Error("salvou um pedido recusado")
			}
		})
	}
}

func TestSaveProfileUnauthorized(t *testing.T) {
	profiles := &fakeProfiles{}
	router := NewRouter(fakeDB{}, nil, &fakeSessions{err: session.ErrNotFound}, profiles, nil, discardLog)
	for _, authorization := range []string{"", "Bearer " + testTokens(t).Access} {
		req := httptest.NewRequest(http.MethodPut, "/v1/me/profile", strings.NewReader(profileBody))
		req.Header.Set("Content-Type", "application/json")
		if authorization != "" {
			req.Header.Set("Authorization", authorization)
		}
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusUnauthorized {
			t.Errorf("status = %d, esperado 401; corpo: %s", rec.Code, rec.Body)
		}
	}
	if profiles.saves != 0 {
		t.Error("salvou sem um token válido")
	}
}

func TestSaveProfileDatabaseError(t *testing.T) {
	logs := &bytes.Buffer{}
	profiles := &fakeProfiles{err: errors.New("banco fora")}
	rec := putProfile(t, profiles, slog.New(slog.NewJSONHandler(logs, nil)), "application/json", profileBody)
	if rec.Code != http.StatusInternalServerError {
		t.Fatalf("status = %d, esperado 500; corpo: %s", rec.Code, rec.Body)
	}
	if body := decode[errorResponse](t, rec); body.Error != "internal_error" {
		t.Errorf("error = %q, esperado internal_error", body.Error)
	}

	// O log do erro tem o id da conta e nada do cadastro. Os trechos são
	// longos para não aparecerem por acaso na hora ou no id.
	if !strings.Contains(logs.String(), profileOwner.ID.String()) {
		t.Errorf("log = %s, esperado o id da conta", logs)
	}
	for _, secret := range []string{"Ana Paula", "529.982", "52998224725", "Marcos", "99876-5432", "991234567"} {
		if strings.Contains(logs.String(), secret) {
			t.Errorf("o log tem %q: %s", secret, logs)
		}
	}
}

func TestSaveProfileOnlyAcceptsPUT(t *testing.T) {
	router := NewRouter(fakeDB{}, nil, &fakeSessions{}, &fakeProfiles{}, nil, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/me/profile", strings.NewReader(profileBody))
	req.Header.Set("Authorization", "Bearer "+testTokens(t).Access)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("status = %d, esperado 405", rec.Code)
	}
}
