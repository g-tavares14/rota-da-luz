package sms

import (
	"context"
	"errors"
	"io"
	"net/http"
	"strings"
	"testing"
)

type fakeTransport func(*http.Request) (*http.Response, error)

func (f fakeTransport) RoundTrip(r *http.Request) (*http.Response, error) {
	defer r.Body.Close()
	return f(r)
}

func TestZenviaSend(t *testing.T) {
	const message = `{"from":"conta","to":"5512991234567","contents":[{"type":"text","text":"codigo 123456"}]}`
	const headerValue = "exemplo-local"
	for _, tc := range []struct {
		name   string
		status int
		reply  string
		wantOK bool
	}{
		{"aceite", 200, message, true},
		{"rede", 0, headerValue, false},
		{"redirecionamento", 307, headerValue, false},
		{"token recusado", 401, headerValue, false},
		{"limite", 429, headerValue, false},
		{"servidor", 503, message, false},
		{"vazia", 200, "", false},
		{"sem mensagem", 200, "{}", false},
		{"outro destino", 200, strings.Replace(message, "4567", "8888", 1), false},
		{"outra mensagem", 200, strings.Replace(message, "codigo", "texto", 1), false},
		{"corpo grande", 200, message + strings.Repeat(" ", maxReplyBytes), false},
		{"JSON a mais", 200, message + "{}", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			calls := 0
			transport := fakeTransport(func(r *http.Request) (*http.Response, error) {
				calls++
				if r.Method != "POST" || r.URL.String() != "https://api.zenvia.com/v2/channels/sms/messages" ||
					r.Header.Get("Content-Type") != "application/json" || r.Header.Get("X-API-TOKEN") != headerValue || r.GetBody != nil {
					t.Fatal("pedido fora do contrato da Zenvia")
				}
				data, err := io.ReadAll(r.Body)
				if err != nil || string(data) != message {
					t.Fatal("mensagem fora do contrato")
				}
				if tc.status == 0 {
					return nil, errors.New(tc.reply + message)
				}
				return &http.Response{
					StatusCode: tc.status, Body: io.NopCloser(strings.NewReader(tc.reply)),
					Header: http.Header{"Location": {"https://outro.example.org/"}},
				}, nil
			})
			err := NewZenvia(headerValue, "conta", transport).Send(t.Context(), "+5512991234567", "codigo 123456")
			if (err == nil) != tc.wantOK || calls != 1 {
				t.Fatalf("aceite=%t, tentativas=%d", err == nil, calls)
			}
			if err != nil && (strings.ContainsAny(err.Error(), "{}") ||
				strings.Contains(err.Error(), headerValue) || strings.Contains(err.Error(), "123456")) {
				t.Fatal("dados do envio no erro")
			}
		})
	}
}

func TestZenviaHonorsContext(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	cancel()
	fake := fakeTransport(func(r *http.Request) (*http.Response, error) {
		if !errors.Is(r.Context().Err(), context.Canceled) {
			t.Fatal("não preservou o cancelamento do serviço")
		}
		return nil, r.Context().Err()
	})
	if err := NewZenvia("teste", "conta", fake).Send(ctx, "+5512991234567", "codigo"); err == nil {
		t.Fatal("aceitou o envio cancelado")
	}
}
