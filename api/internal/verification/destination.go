package verification

import (
	"net/mail"
	"strings"
	"unicode"
	"unicode/utf8"
)

// Destination é um celular ou e-mail já validado e normalizado.
type Destination struct {
	Channel Channel
	// Celular em E.164 (+5512991234567) ou e-mail em minúsculas.
	Value string
}

// areaCodes são os 67 DDDs válidos da Anatel (seção 2.1 da especificação).
var areaCodes = map[string]bool{}

func init() {
	for _, ddd := range strings.Fields(`
		11 12 13 14 15 16 17 18 19
		21 22 24 27 28
		31 32 33 34 35 37 38
		41 42 43 44 45 46 47 48 49
		51 53 54 55
		61 62 63 64 65 66 67 68 69
		71 73 74 75 77 79
		81 82 83 84 85 86 87 88 89
		91 92 93 94 95 96 97 98 99`) {
		areaCodes[ddd] = true
	}
}

// Limites de tamanho do e-mail (RFC 5321).
const (
	maxEmailLength      = 254
	maxEmailLocalLength = 64
)

// NormalizeDestination valida o destino conforme o canal.
func NormalizeDestination(channel Channel, text string) (Destination, error) {
	switch channel {
	case ChannelSMS:
		return NormalizePhone(text)
	case ChannelEmail:
		return NormalizeEmail(text)
	default:
		return Destination{}, ErrInvalidRequest
	}
}

// NormalizePhone valida um celular brasileiro e devolve em E.164.
// Aceita com ou sem pontuação e com ou sem o +55 na frente.
func NormalizePhone(text string) (Destination, error) {
	digits := strings.Map(func(r rune) rune {
		if r >= '0' && r <= '9' {
			return r
		}
		return -1
	}, text)

	if len(digits) == 13 && strings.HasPrefix(digits, "55") {
		digits = digits[2:]
	}
	if len(digits) != 11 {
		return Destination{}, ErrInvalidPhone
	}
	if !areaCodes[digits[:2]] {
		return Destination{}, ErrInvalidAreaCode
	}
	// Todo celular no Brasil tem 9 números e começa com 9. Fixo não recebe SMS.
	if digits[2] != '9' {
		return Destination{}, ErrInvalidPhone
	}
	return Destination{Channel: ChannelSMS, Value: "+55" + digits}, nil
}

// NormalizeEmail valida um e-mail e devolve em minúsculas.
func NormalizeEmail(text string) (Destination, error) {
	s := strings.TrimSpace(text)
	if len(s) > maxEmailLength || strings.Count(s, "@") != 1 {
		return Destination{}, ErrInvalidEmail
	}
	// ParseAddress também aceita "Ana <ana@x.com>"; comparar com o texto
	// recusa essas formas.
	addr, err := mail.ParseAddress(s)
	if err != nil || addr.Address != s {
		return Destination{}, ErrInvalidEmail
	}

	local, domain, _ := strings.Cut(s, "@")
	if local == "" || len(local) > maxEmailLocalLength || !validEmailDomain(domain) {
		return Destination{}, ErrInvalidEmail
	}
	return Destination{Channel: ChannelEmail, Value: strings.ToLower(s)}, nil
}

// validEmailDomain exige pelo menos um ponto, sem partes vazias, e a última
// parte com 2 letras ou mais.
func validEmailDomain(domain string) bool {
	labels := strings.Split(domain, ".")
	if len(labels) < 2 {
		return false
	}
	for _, label := range labels {
		if label == "" {
			return false
		}
	}
	tld := labels[len(labels)-1]
	if utf8.RuneCountInString(tld) < 2 {
		return false
	}
	for _, r := range tld {
		if !unicode.IsLetter(r) {
			return false
		}
	}
	return true
}

// LimitKey é a chave que os limites de envio contam para um destino já
// normalizado. No e-mail, tira o "+sufixo" antes do @: ana+1@email.com e
// ana+2@email.com chegam na mesma caixa e contam juntos, senão daria para
// lotar a caixa de alguém trocando o sufixo. O código continua indo para o
// endereço digitado; a chave só serve para contar.
func LimitKey(channel Channel, value string) string {
	if channel != ChannelEmail {
		return value
	}
	local, domain, ok := strings.Cut(value, "@")
	if !ok {
		return value
	}
	if base, _, found := strings.Cut(local, "+"); found && base != "" {
		return base + "@" + domain
	}
	return value
}

// Masked devolve o destino escondido para mostrar na tela:
// "(12) 9****-4567" ou "a***@email.com".
func (d Destination) Masked() string {
	return MaskDestination(d.Channel, d.Value)
}

// MaskDestination esconde um destino já normalizado.
func MaskDestination(channel Channel, value string) string {
	switch channel {
	case ChannelSMS:
		// +55 DD 9XXXX XXXX
		if len(value) != 14 {
			return "****"
		}
		return "(" + value[3:5] + ") " + value[5:6] + "****-" + value[10:]
	case ChannelEmail:
		local, domain, ok := strings.Cut(value, "@")
		if !ok || local == "" {
			return "***"
		}
		first, _ := utf8.DecodeRuneInString(local)
		return string(first) + "***@" + domain
	default:
		return "***"
	}
}
