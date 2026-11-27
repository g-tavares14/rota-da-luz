package session

import (
	"bytes"
	"crypto/sha256"
	"net/netip"
	"strings"
	"testing"
	"unicode/utf8"
)

func TestNewAppSession(t *testing.T) {
	ip := netip.MustParseAddr("203.0.113.7")
	s, tokens := NewAppSession(ip, "RotaDaLuz/1.0 (Android 15)", DefaultAppPolicy)

	for _, tc := range []struct {
		name, token, prefix string
		hash                []byte
	}{
		{"acesso", tokens.Access, PrefixAccess, s.AccessHash},
		{"renovação", tokens.Refresh, PrefixRefresh, s.RefreshHash},
	} {
		if !strings.HasPrefix(tc.token, tc.prefix) {
			t.Errorf("token de %s = %q, esperado com prefixo %q", tc.name, tc.token, tc.prefix)
		}
		// 32 bytes em base64url sem "=" dão 43 caracteres.
		if got := len(tc.token) - len(tc.prefix); got != 43 {
			t.Errorf("token de %s tem %d caracteres depois do prefixo, esperado 43", tc.name, got)
		}
		want := sha256.Sum256([]byte(tc.token))
		if !bytes.Equal(tc.hash, want[:]) {
			t.Errorf("hash do token de %s não é o SHA-256 dele", tc.name)
		}
	}
	if tokens.Access[len(PrefixAccess):] == tokens.Refresh[len(PrefixRefresh):] {
		t.Error("os dois tokens saíram iguais")
	}
	if s.IP != ip || s.UserAgent != "RotaDaLuz/1.0 (Android 15)" || s.Policy != DefaultAppPolicy {
		t.Errorf("sessão = %+v", s)
	}

	other, otherTokens := NewAppSession(ip, "", DefaultAppPolicy)
	if other.ID == s.ID || otherTokens.Access == tokens.Access || otherTokens.Refresh == tokens.Refresh {
		t.Error("duas sessões saíram com o mesmo id ou token")
	}
}

func TestTruncateUserAgent(t *testing.T) {
	cases := []struct {
		name, in, want string
		n              int
	}{
		{"cabe", "curto", "curto", 10},
		{"corta", "abcdefghij", "abcde", 5},
		// "é" tem 2 bytes: cortar no meio dele tira o caractere inteiro.
		{"não quebra UTF-8", "abcdé", "abcd", 5},
		{"tira bytes inválidos", "ab\xffcd", "abcd", 10},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got := truncate(tc.in, tc.n)
			if got != tc.want || !utf8.ValidString(got) {
				t.Errorf("truncate(%q, %d) = %q, esperado %q", tc.in, tc.n, got, tc.want)
			}
		})
	}

	s, _ := NewAppSession(netip.MustParseAddr("203.0.113.7"), strings.Repeat("a", 1000), DefaultAppPolicy)
	if len(s.UserAgent) != maxUserAgent {
		t.Errorf("User-Agent com %d bytes, esperado %d", len(s.UserAgent), maxUserAgent)
	}
}

func TestValidAccessToken(t *testing.T) {
	_, tokens := NewAppSession(netip.MustParseAddr("203.0.113.7"), "teste", DefaultAppPolicy)
	for _, tc := range []struct {
		name  string
		token string
		want  bool
	}{
		{"acesso", tokens.Access, true},
		{"renovação", tokens.Refresh, false},
		{"painel", "rdl_ps_" + strings.TrimPrefix(tokens.Access, PrefixAccess), false},
		{"sem prefixo", strings.TrimPrefix(tokens.Access, PrefixAccess), false},
		{"curto", tokens.Access[:len(tokens.Access)-1], false},
		{"comprido", tokens.Access + "A", false},
		{"fora do base64url", tokens.Access[:len(tokens.Access)-1] + "/", false},
		{"com =", tokens.Access[:len(tokens.Access)-1] + "=", false},
		{"vazio", "", false},
	} {
		if got := ValidAccessToken(tc.token); got != tc.want {
			t.Errorf("%s: ValidAccessToken = %v, esperado %v", tc.name, got, tc.want)
		}
	}
}
