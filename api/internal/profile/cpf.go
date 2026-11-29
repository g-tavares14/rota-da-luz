package profile

import (
	"errors"
	"strings"
)

// Problemas do CPF. Cada um tem a sua mensagem na tela (seção 7).
var (
	ErrCPFMissing = errors.New("profile: CPF vazio")
	ErrCPFLength  = errors.New("profile: CPF sem 11 números")
	ErrCPFInvalid = errors.New("profile: CPF não existe")
)

// cpfLength é quantos números um CPF tem, com os 2 verificadores no fim.
const cpfLength = 11

// NormalizeCPF confere um CPF e devolve só os 11 números. Aceita com ou sem
// pontos, hífen e espaços; letras, como as de um passaporte, não.
func NormalizeCPF(text string) (string, error) {
	digits := strings.Map(func(r rune) rune {
		switch r {
		case '.', '-', ' ':
			return -1
		}
		return r
	}, text)

	if digits == "" {
		return "", ErrCPFMissing
	}
	if len(digits) != cpfLength || strings.Trim(digits, "0123456789") != "" {
		return "", ErrCPFLength
	}
	if strings.Count(digits, digits[:1]) == cpfLength {
		// 000.000.000-00, 111.111.111-11... passam na conta dos dígitos
		// verificadores, mas não existem.
		return "", ErrCPFInvalid
	}
	if digits[9] != cpfCheckDigit(digits[:9]) || digits[10] != cpfCheckDigit(digits[:10]) {
		return "", ErrCPFInvalid
	}
	return digits, nil
}

// cpfCheckDigit calcula o dígito verificador que vem depois de digits, pela
// conta da Receita Federal (módulo 11): o último número tem peso 2, o
// anterior 3, e assim por diante.
func cpfCheckDigit(digits string) byte {
	sum := 0
	for i, d := range []byte(digits) {
		sum += int(d-'0') * (len(digits) + 1 - i)
	}
	rest := sum % 11
	if rest < 2 {
		return '0'
	}
	return "0123456789"[11-rest]
}

// MaskCPF esconde um CPF já normalizado e deixa só os seis números do meio,
// como o governo publica: "•••.982.247-••" (seção 2.2).
func MaskCPF(cpf string) string {
	if len(cpf) != cpfLength {
		return "•••.•••.•••-••"
	}
	return "•••." + cpf[3:6] + "." + cpf[6:9] + "-••"
}
