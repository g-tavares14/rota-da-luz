package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

const testVerificationID = "0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c"

func postConfirmation(t *testing.T, codes Codes, id, body, contentType string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, codes, nil, nil, nil, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/verifications/"+id+"/confirmation", strings.NewReader(body))
	req.Header.Set("Content-Type", contentType)
	req.Header.Set("User-Agent", "RotaDaLuz/1.0 (Android 15)")
	req.RemoteAddr = "203.0.113.7:51234"
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestConfirmCodeOK(t *testing.T) {
	now := time.Date(2027, 3, 10, 9, 1, 0, 0, time.FixedZone("BRT", -3*3600))
	accountID := uuid.MustParse("5f1c2a3b-4c5d-4e6f-8a9b-0c1d2e3f4a5b")
	codes := &fakeCodes{issued: session.Issued{
		Tokens:  session.Tokens{Access: "rdl_at_acesso", Refresh: "rdl_rt_renovacao"},
		Expiry:  session.Expiry{AccessExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(90 * 24 * time.Hour)},
		Account: session.Account{ID: accountID},
	}}

	rec := postConfirmation(t, codes, testVerificationID, `{"code":"004512"}`, "application/json")

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, esperado 200; corpo: %s", rec.Code, rec.Body)
	}
	if got := rec.Header().Get("Cache-Control"); got != "no-store" {
		t.Errorf("Cache-Control = %q, esperado no-store", got)
	}
	wantReq := verification.ConfirmRequest{
		ID:        uuid.MustParse(testVerificationID),
		Code:      "004512",
		IP:        netip.MustParseAddr("203.0.113.7"),
		UserAgent: "RotaDaLuz/1.0 (Android 15)",
	}
	if codes.gotConfirm != wantReq {
		t.Errorf("pedido = %+v, esperado %+v", codes.gotConfirm, wantReq)
	}

	body := decode[map[string]any](t, rec)
	want := map[string]any{
		"access_token":       "rdl_at_acesso",
		"access_expires_at":  "2027-03-10T13:01:00Z",
		"refresh_token":      "rdl_rt_renovacao",
		"refresh_expires_at": "2027-06-08T12:01:00Z",
		"account":            map[string]any{"id": accountID.String(), "profile_complete": false},
	}
	if fmt.Sprint(body) != fmt.Sprint(want) {
		t.Errorf("corpo = %v, esperado %v", body, want)
	}
}

func TestConfirmCodeErrors(t *testing.T) {
	cases := []struct {
		name          string
		err           error
		wantStatus    int
		wantError     string
		wantMessage   string
		wantRemaining any
	}{
		{"código errado", &verification.WrongCodeError{Remaining: 3}, 422, "wrong_code",
			"Código errado. Você ainda tem 3 tentativas.", float64(3)},
		{"última tentativa", &verification.WrongCodeError{Remaining: 1}, 422, "wrong_code",
			"Código errado. Você tem mais 1 tentativa.", float64(1)},
		{"formato", verification.ErrInvalidCode, 422, "invalid_code", "Faltam números: o código tem 6.", nil},
		{"vencido", verification.ErrCodeExpired, 410, "code_expired", "Este código venceu. Peça um novo.", nil},
		{"bloqueado", verification.ErrCodeBlocked, 410, "code_blocked", "Você errou 5 vezes. Peça um novo código.", nil},
		{"substituído", verification.ErrCodeReplaced, 410, "code_replaced",
			"Você pediu um código mais novo. Use o último que chegou.", nil},
		{"usado", verification.ErrCodeUsed, 410, "code_used", "Este código já foi usado. Peça um novo.", nil},
		{"não encontrada", verification.ErrVerificationNotFound, 404, "verification_not_found", "Peça um novo código.", nil},
		{"falha interna", errors.New("banco caiu"), 500, "internal_error", msgInternal, nil},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			rec := postConfirmation(t, &fakeCodes{err: tc.err}, testVerificationID, `{"code":"004512"}`, "application/json")

			if rec.Code != tc.wantStatus {
				t.Errorf("status = %d, esperado %d", rec.Code, tc.wantStatus)
			}
			body := decode[map[string]any](t, rec)
			if body["error"] != tc.wantError || body["message"] != tc.wantMessage {
				t.Errorf("corpo = %v, esperado %s / %q", body, tc.wantError, tc.wantMessage)
			}
			if body["attempts_remaining"] != tc.wantRemaining {
				t.Errorf("attempts_remaining = %v, esperado %v", body["attempts_remaining"], tc.wantRemaining)
			}
		})
	}
}

func TestConfirmCodeBadRequests(t *testing.T) {
	cases := []struct {
		name, id, body, contentType string
		wantStatus                  int
		wantError                   string
	}{
		{"id que não é UUID", "abc", `{"code":"004512"}`, "application/json", 404, "verification_not_found"},
		{"sem JSON", testVerificationID, `code=004512`, "application/x-www-form-urlencoded", 415, "unsupported_media_type"},
		{"JSON quebrado", testVerificationID, `{"code":`, "application/json", 400, "invalid_request"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			codes := &fakeCodes{}
			rec := postConfirmation(t, codes, tc.id, tc.body, tc.contentType)

			if rec.Code != tc.wantStatus {
				t.Errorf("status = %d, esperado %d", rec.Code, tc.wantStatus)
			}
			if body := decode[map[string]any](t, rec); body["error"] != tc.wantError {
				t.Errorf("error = %v, esperado %s", body["error"], tc.wantError)
			}
			if codes.gotConfirm != (verification.ConfirmRequest{}) {
				t.Error("chamou o serviço com um pedido inválido")
			}
		})
	}
}
