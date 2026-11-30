package verification

import (
	"errors"
	"strings"
	"testing"
)

func TestNormalizePhone(t *testing.T) {
	// Os exemplos da seção 2.1 da especificação, e mais alguns.
	cases := []struct {
		typed   string
		want    string
		wantErr error
	}{
		{"(12) 99123-4567", "+5512991234567", nil},
		{"+55 12 99123-4567", "+5512991234567", nil},
		{"12991234567", "+5512991234567", nil},
		{"  5512991234567  ", "+5512991234567", nil},
		{"(11) 98765-4321", "+5511987654321", nil},
		{"(99) 91234-5678", "+5599912345678", nil},
		{"(12) 3123-4567", "", ErrInvalidPhone},     // fixo
		{"(20) 99123-4567", "", ErrInvalidAreaCode}, // DDD não existe
		{"(00) 99123-4567", "", ErrInvalidAreaCode},
		{"(90) 99123-4567", "", ErrInvalidAreaCode},
		{"(12) 89123-4567", "", ErrInvalidPhone},  // não começa com 9
		{"+351 912 345 678", "", ErrInvalidPhone}, // outro país
		{"", "", ErrInvalidPhone},
		{"129912345678", "", ErrInvalidPhone}, // 12 números
		{"5412991234567", "", ErrInvalidPhone},
	}

	for _, c := range cases {
		t.Run(c.typed, func(t *testing.T) {
			got, err := NormalizePhone(c.typed)
			if !errors.Is(err, c.wantErr) {
				t.Fatalf("erro = %v, esperado %v", err, c.wantErr)
			}
			if got.Value != c.want {
				t.Errorf("valor = %q, esperado %q", got.Value, c.want)
			}
			if c.wantErr == nil && got.Channel != ChannelSMS {
				t.Errorf("canal = %q, esperado sms", got.Channel)
			}
		})
	}
}

func TestAreaCodesHas67(t *testing.T) {
	if len(areaCodes) != 67 {
		t.Errorf("há %d DDDs, a Anatel tem 67", len(areaCodes))
	}
}

func TestNormalizeEmail(t *testing.T) {
	cases := []struct {
		typed string
		want  string // vazio: inválido
	}{
		{"ana@email.com", "ana@email.com"},
		{"  Ana.Silva@Email.COM ", "ana.silva@email.com"},
		{"ana+trilha@sub.dominio.com.br", "ana+trilha@sub.dominio.com.br"},
		{"Ana <ana@email.com>", ""},
		{"ana@email", ""},
		{"ana@.email.com", ""},
		{"ana@email.com.", ""},
		{"ana@email..com", ""},
		{"ana@email.c", ""},
		{"ana@email.c0m", ""},
		{"ana@@email.com", ""},
		{"ana", ""},
		{"@email.com", ""},
		{"", ""},
		{strings.Repeat("a", 65) + "@email.com", ""},
		{"a@" + strings.Repeat("b", 250) + ".com", ""},
	}

	for _, c := range cases {
		t.Run(c.typed, func(t *testing.T) {
			got, err := NormalizeEmail(c.typed)
			if c.want == "" {
				if !errors.Is(err, ErrInvalidEmail) {
					t.Errorf("esperava ErrInvalidEmail, veio %v (%q)", err, got.Value)
				}
				return
			}
			if err != nil {
				t.Fatalf("erro inesperado: %v", err)
			}
			if got.Value != c.want || got.Channel != ChannelEmail {
				t.Errorf("destino = %+v, esperado %q", got, c.want)
			}
		})
	}
}

func TestNormalizeDestinationRejectsUnknownChannel(t *testing.T) {
	if _, err := NormalizeDestination("pombo", "ana@email.com"); !errors.Is(err, ErrInvalidRequest) {
		t.Errorf("erro = %v, esperado ErrInvalidRequest", err)
	}
}

func TestMasked(t *testing.T) {
	cases := []struct {
		dest Destination
		want string
	}{
		{Destination{ChannelSMS, "+5512991234567"}, "(12) 9****-4567"},
		{Destination{ChannelEmail, "ana.silva@email.com"}, "a***@email.com"},
		{Destination{ChannelEmail, "ébano@email.com"}, "é***@email.com"},
		{Destination{ChannelSMS, "curto"}, "****"},
	}
	for _, c := range cases {
		if got := c.dest.Masked(); got != c.want {
			t.Errorf("Masked(%q) = %q, esperado %q", c.dest.Value, got, c.want)
		}
	}
}

func TestLimitKey(t *testing.T) {
	cases := []struct {
		channel Channel
		value   string
		want    string
	}{
		{ChannelEmail, "ana+1@email.com", "ana@email.com"},
		{ChannelEmail, "ana+loja+2@email.com", "ana@email.com"},
		{ChannelEmail, "ana@email.com", "ana@email.com"},
		// Sem nada antes do "+", não há caixa "base" para juntar.
		{ChannelEmail, "+ana@email.com", "+ana@email.com"},
		{ChannelSMS, "+5512991234567", "+5512991234567"},
	}
	for _, c := range cases {
		if got := LimitKey(c.channel, c.value); got != c.want {
			t.Errorf("LimitKey(%s, %q) = %q, esperado %q", c.channel, c.value, got, c.want)
		}
	}
}
