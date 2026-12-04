package httpapi

import (
	"context"
	"encoding/json"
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

// fakeCodes cumpre Codes e guarda o último pedido.
type fakeCodes struct {
	got  verification.Request
	sent verification.Sent
	err  error

	gotConfirm verification.ConfirmRequest
	issued     session.Issued
}

func (f *fakeCodes) RequestCode(_ context.Context, req verification.Request) (verification.Sent, error) {
	f.got = req
	return f.sent, f.err
}

func (f *fakeCodes) ConfirmAppLogin(_ context.Context, req verification.ConfirmRequest) (session.Issued, error) {
	f.gotConfirm = req
	return f.issued, f.err
}

func postVerification(t *testing.T, codes Codes, body string) *httptest.ResponseRecorder {
	t.Helper()
	return postVerificationWith(t, codes, body, "application/json", "203.0.113.7:51234")
}

func postVerificationWith(t *testing.T, codes Codes, body, contentType, remoteAddr string) *httptest.ResponseRecorder {
	t.Helper()
	router := NewRouter(fakeDB{}, codes, nil, nil, nil, discardLog)
	req := httptest.NewRequest(http.MethodPost, "/v1/verifications", strings.NewReader(body))
	req.Header.Set("Content-Type", contentType)
	req.RemoteAddr = remoteAddr
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func decode[T any](t *testing.T, rec *httptest.ResponseRecorder) T {
	t.Helper()
	var v T
	if err := json.NewDecoder(rec.Body).Decode(&v); err != nil {
		t.Fatalf("corpo não é JSON: %v", err)
	}
	return v
}

func TestRequestCodeCreated(t *testing.T) {
	now := time.Date(2027, 3, 10, 9, 0, 0, 0, time.UTC)
	id := uuid.MustParse("0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c")
	codes := &fakeCodes{sent: verification.Sent{
		ID:                id,
		Channel:           verification.ChannelSMS,
		MaskedDestination: "(12) 9****-4567",
		ExpiresAt:         now.Add(10 * time.Minute),
		ResendAt:          now.Add(time.Minute),
	}}

	rec := postVerification(t, codes, `{"channel":"sms","destination":"(12) 99123-4567","purpose":"app_login"}`)

	if rec.Code != http.StatusCreated {
		t.Fatalf("status = %d, esperado 201; corpo: %s", rec.Code, rec.Body)
	}
	wantReq := verification.Request{
		Channel:     verification.ChannelSMS,
		Destination: "(12) 99123-4567",
		Purpose:     verification.PurposeAppLogin,
		IP:          netip.MustParseAddr("203.0.113.7"),
	}
	if codes.got != wantReq {
		t.Errorf("pedido = %+v, esperado %+v", codes.got, wantReq)
	}

	body := decode[map[string]string](t, rec)
	want := map[string]string{
		"id":                 id.String(),
		"channel":            "sms",
		"masked_destination": "(12) 9****-4567",
		"expires_at":         "2027-03-10T09:10:00Z",
		"resend_at":          "2027-03-10T09:01:00Z",
	}
	if fmt.Sprint(body) != fmt.Sprint(want) {
		t.Errorf("corpo = %v, esperado %v", body, want)
	}
}

func TestRequestCodeErrors(t *testing.T) {
	now := time.Now()
	cases := []struct {
		name        string
		body        string
		err         error
		wantStatus  int
		wantError   string
		wantMessage string
		wantRetry   string // cabeçalho Retry-After
	}{
		{
			name: "JSON quebrado", body: `{"channel":`,
			wantStatus: 400, wantError: "invalid_request",
			wantMessage: msgInvalidRequest,
		},
		{
			name: "canal desconhecido", err: verification.ErrInvalidRequest,
			wantStatus: 400, wantError: "invalid_request",
			wantMessage: msgInvalidRequest,
		},
		{
			name: "celular inválido", err: verification.ErrInvalidPhone,
			wantStatus: 422, wantError: "invalid_phone",
			wantMessage: "Confira o número: o DDD e mais 9 números, começando com 9.",
		},
		{
			name: "DDD inválido", err: verification.ErrInvalidAreaCode,
			wantStatus: 422, wantError: "invalid_area_code",
			wantMessage: "Este DDD não existe. Confira os 2 primeiros números.",
		},
		{
			name: "e-mail inválido", err: verification.ErrInvalidEmail,
			wantStatus: 422, wantError: "invalid_email",
			wantMessage: "Confira o e-mail, ex.: nome@email.com",
		},
		{
			name:       "reenvio cedo demais",
			err:        &verification.ResendTooSoonError{ResendAt: now.Add(42 * time.Second), Wait: 41500 * time.Millisecond},
			wantStatus: 429, wantError: "resend_too_soon",
			wantMessage: "Espere 0:42 para pedir outro código.", wantRetry: "42",
		},
		{
			name:       "limite de envios",
			err:        &verification.TooManyCodesError{RetryAt: now.Add(40 * time.Minute), Wait: 39*time.Minute + 10*time.Second},
			wantStatus: 429, wantError: "too_many_codes",
			wantMessage: "Você pediu muitos códigos. Tente de novo em 40 minutos.", wantRetry: "2350",
		},
		{
			name: "falha no envio do SMS", err: fmt.Errorf("%w: timeout", verification.ErrSendFailed),
			wantStatus: 503, wantError: "send_failed",
			wantMessage: "Não conseguimos enviar o código agora. Tente de novo ou use o e-mail.",
		},
		{
			name: "falha no envio do e-mail", body: `{"channel":"email","destination":"a@b.com","purpose":"app_login"}`,
			err:        fmt.Errorf("%w: timeout", verification.ErrSendFailed),
			wantStatus: 503, wantError: "send_failed",
			wantMessage: "Não conseguimos enviar o código agora. Tente de novo daqui a pouco.",
		},
		{
			name: "erro interno", err: errors.New("banco fora do ar"),
			wantStatus: 500, wantError: "internal_error",
			wantMessage: msgInternal,
		},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			body := c.body
			if body == "" {
				body = `{"channel":"sms","destination":"12991234567","purpose":"app_login"}`
			}

			rec := postVerification(t, &fakeCodes{err: c.err}, body)

			if rec.Code != c.wantStatus {
				t.Errorf("status = %d, esperado %d", rec.Code, c.wantStatus)
			}
			got := decode[errorResponse](t, rec)
			if got.Error != c.wantError || got.Message != c.wantMessage {
				t.Errorf("erro = %q %q, esperado %q %q", got.Error, got.Message, c.wantError, c.wantMessage)
			}
			if h := rec.Header().Get("Retry-After"); h != c.wantRetry {
				t.Errorf("Retry-After = %q, esperado %q", h, c.wantRetry)
			}
		})
	}
}

func TestRequestCodeAcceptsOnlyAppLogin(t *testing.T) {
	for _, purpose := range []string{"panel_login", "", "outra"} {
		t.Run(purpose, func(t *testing.T) {
			codes := &fakeCodes{}
			rec := postVerification(t, codes,
				`{"channel":"sms","destination":"(12) 99123-4567","purpose":"`+purpose+`"}`)

			if rec.Code != http.StatusBadRequest {
				t.Fatalf("status = %d, esperado 400", rec.Code)
			}
			if got := decode[errorResponse](t, rec); got.Error != "invalid_request" {
				t.Errorf("error = %q, esperado invalid_request", got.Error)
			}
			// O serviço nem é chamado: o pedido não conta no limite do destino.
			if codes.got != (verification.Request{}) {
				t.Errorf("o serviço recebeu o pedido %+v", codes.got)
			}
		})
	}
}

func TestRequestCodeRejectsHugeBody(t *testing.T) {
	big := `{"channel":"sms","destination":"` + strings.Repeat("1", maxRequestBody) + `"}`

	rec := postVerification(t, &fakeCodes{}, big)

	if rec.Code != http.StatusBadRequest {
		t.Errorf("status = %d, esperado 400", rec.Code)
	}
}

func TestRequestCodeRequiresJSON(t *testing.T) {
	const body = `{"channel":"sms","destination":"12991234567","purpose":"app_login"}`
	cases := []struct {
		contentType string
		wantStatus  int
	}{
		{"application/json", http.StatusCreated},
		{"application/json; charset=utf-8", http.StatusCreated},
		{"text/plain", http.StatusUnsupportedMediaType},
		{"application/x-www-form-urlencoded", http.StatusUnsupportedMediaType},
		{"", http.StatusUnsupportedMediaType},
	}
	for _, c := range cases {
		t.Run(c.contentType, func(t *testing.T) {
			codes := &fakeCodes{}
			rec := postVerificationWith(t, codes, body, c.contentType, "203.0.113.7:51234")

			if rec.Code != c.wantStatus {
				t.Fatalf("status = %d, esperado %d", rec.Code, c.wantStatus)
			}
			if c.wantStatus == http.StatusUnsupportedMediaType {
				if got := decode[errorResponse](t, rec); got.Error != "unsupported_media_type" {
					t.Errorf("erro = %q", got.Error)
				}
				if codes.got != (verification.Request{}) {
					t.Error("chamou o serviço com um pedido que não é JSON")
				}
			}
		})
	}
}

func TestRequestCodeGroupsIPv6ByNetwork(t *testing.T) {
	cases := map[string]string{
		"203.0.113.7:51234":                   "203.0.113.7",
		"[::ffff:203.0.113.7]:51234":          "203.0.113.7",
		"[2001:db8:1:2:aaaa:bbbb:cccc:1]:443": "2001:db8:1:2::",
		"[2001:db8:1:2::ffff]:443":            "2001:db8:1:2::",
		"[fe80::1%en0]:443":                   "fe80::",
		"sem-porta":                           "::",
	}
	for remote, want := range cases {
		t.Run(remote, func(t *testing.T) {
			codes := &fakeCodes{}
			postVerificationWith(t, codes, `{"channel":"sms","destination":"1","purpose":"app_login"}`, "application/json", remote)
			if got := codes.got.IP.String(); got != want {
				t.Errorf("IP = %s, esperado %s", got, want)
			}
		})
	}
}

func TestFormatWait(t *testing.T) {
	cases := map[time.Duration]string{
		10 * time.Second:                  "1 minuto",
		39*time.Minute + 10*time.Second:   "40 minutos",
		59 * time.Minute:                  "59 minutos",
		time.Hour:                         "1 hora",
		12*time.Hour + 30*time.Minute:     "13 horas",
		2*time.Minute + 1*time.Nanosecond: "3 minutos",
	}
	for wait, want := range cases {
		if got := formatWait(wait); got != want {
			t.Errorf("formatWait(%v) = %q, esperado %q", wait, got, want)
		}
	}
}
