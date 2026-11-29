package profile

import (
	"errors"
	"strings"
	"testing"
)

func TestNormalizeCPF(t *testing.T) {
	for _, tc := range []struct {
		name string
		text string
		want string
	}{
		{"com pontuação", "529.982.247-25", "52998224725"},
		{"só números", "52998224725", "52998224725"},
		{"com espaços", " 529 982 247 25 ", "52998224725"},
		// Resto 0 ou 1 na conta dá o verificador 0.
		{"primeiro verificador com resto 0", "111.222.301-09", "11122230109"},
		{"primeiro verificador com resto 1", "111.222.307-02", "11122230702"},
		{"segundo verificador com resto 0", "111.222.303-70", "11122230370"},
		{"segundo verificador com resto 1", "111.222.302-90", "11122230290"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			got, err := NormalizeCPF(tc.text)
			if err != nil {
				t.Fatalf("NormalizeCPF: %v", err)
			}
			if got != tc.want {
				t.Errorf("CPF = %q, esperado %q", got, tc.want)
			}
		})
	}
}

func TestNormalizeCPFRejects(t *testing.T) {
	for _, tc := range []struct {
		name string
		text string
		want error
	}{
		{"vazio", "", ErrCPFMissing},
		{"só espaços", "   ", ErrCPFMissing},
		{"só a máscara", "...-", ErrCPFMissing},
		{"10 números", "529.982.247-2", ErrCPFLength},
		{"12 números", "529.982.247-255", ErrCPFLength},
		{"passaporte", "FX123456", ErrCPFLength},
		{"passaporte com 11 caracteres", "FX123456789", ErrCPFLength},
		{"letra no meio de um CPF válido", "529.982.247-25A", ErrCPFLength},
		{"números de outro alfabeto", "٥٢٩٩٨٢٢٤٧٢٥", ErrCPFLength},
		{"último dígito trocado", "529.982.247-26", ErrCPFInvalid},
		{"primeiro verificador trocado", "529.982.247-35", ErrCPFInvalid},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got, err := NormalizeCPF(tc.text); !errors.Is(err, tc.want) || got != "" {
				t.Errorf("NormalizeCPF = %q, %v; esperado %v", got, err, tc.want)
			}
		})
	}
}

func TestNormalizeCPFRejectsRepeatedDigit(t *testing.T) {
	for _, digit := range strings.Split("0123456789", "") {
		if _, err := NormalizeCPF(strings.Repeat(digit, cpfLength)); !errors.Is(err, ErrCPFInvalid) {
			t.Errorf("11 números %s: erro = %v, esperado ErrCPFInvalid", digit, err)
		}
	}
}

func TestMaskCPF(t *testing.T) {
	if got, want := MaskCPF("52998224725"), "•••.982.247-••"; got != want {
		t.Errorf("MaskCPF = %q, esperado %q", got, want)
	}
	// Um valor que não é um CPF normalizado não pode aparecer na máscara.
	if got := MaskCPF("529982"); strings.ContainsAny(got, "0123456789") {
		t.Errorf("MaskCPF = %q, esperado nenhum número", got)
	}
}
