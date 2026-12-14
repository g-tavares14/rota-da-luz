package certificate

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	_ "time/tzdata" // O dia civil da emissão é o mesmo no PDF e na consulta.
	"unicode"
	"unicode/utf8"
)

var (
	publicCode = regexp.MustCompile("^[0-9a-f]{32}$")
	label      = regexp.MustCompile("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$")
)

// NewCode sorteia 128 bits, sem derivar do pedido ou de dados pessoais.
func NewCode() string {
	var b [16]byte
	_, _ = rand.Read(b[:])
	return hex.EncodeToString(b[:])
}

// ValidCode só aceita o formato canônico impresso.
func ValidCode(code string) bool { return publicCode.MatchString(code) }

// ValidateBaseURL exige uma origem configurada, não o Host da requisição.
// Não aceita caminho, credenciais, consulta ou fragmento, nem vazios.
func ValidateBaseURL(raw string) error {
	bad := errors.New("CERTIFICATE_BASE_URL precisa de uma origem HTTPS sem caminho")
	u, err := url.Parse(raw)
	if err != nil || len(raw) > 200 || u.Scheme != "https" || u.Host == "" || raw != "https://"+u.Host || strings.HasSuffix(u.Host, ":") {
		return bad
	}
	for part := range strings.SplitSeq(u.Hostname(), ".") {
		if !label.MatchString(part) {
			return bad
		}
	}
	if u.Port() != "" {
		port, err := strconv.ParseUint(u.Port(), 10, 16)
		if err != nil || port == 0 {
			return bad
		}
	}
	return nil
}

// A fonte da amostra cobre os caracteres latinos de uso local. Não omitir
// silenciosamente um glifo desconhecido nem aceitar quebras na identidade.
func fitsTemplate(s string) bool {
	return utf8.ValidString(s) && s != "" && len(s) <= 400 && utf8.RuneCountInString(s) <= 100 && strings.TrimSpace(s) == s &&
		!strings.ContainsFunc(s, func(r rune) bool {
			return unicode.IsControl(r) || (r > 0xff && !strings.ContainsRune("‘’“”–—", r)) || r == 0xad || r == 0xb5
		})
}

// ValidateIssuer rejeita identificação ausente ou incompatível com o modelo.
func ValidateIssuer(issuer string) error {
	if !fitsTemplate(issuer) {
		return errors.New("CERTIFICATE_ISSUER deve ter de 1 a 100 caracteres aceitos pela fonte")
	}
	return nil
}

// LocalDate formata no dia da rota mesmo se o servidor estiver em UTC.
func LocalDate(t time.Time) string {
	zone, _ := time.LoadLocation("America/Sao_Paulo")
	return t.In(zone).Format("02/01/2006")
}
