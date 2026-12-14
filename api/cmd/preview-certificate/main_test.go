package main

import (
	"strings"
	"testing"
)

func TestPreview(t *testing.T) {
	for _, tc := range []struct {
		args []string
		want []string
	}{
		{[]string{"-roseira=qr", "-aparecida=approved"}, []string{"aptas para liberação automática"}},
		{[]string{"-roseira=manual", "-aparecida=missing"}, []string{"revisão:", "roseira: código digitado", "aparecida: falta"}},
		{[]string{"-guararema=test", "-taubate=flagged", "-paraibuna=rejected"}, []string{"guararema: falta", "taubate: sinais combinados", "paraibuna: carimbo recusado"}},
	} {
		var out strings.Builder
		if err := run(tc.args, &out); err != nil {
			t.Fatal(err)
		}
		for _, text := range append(tc.want, "Simulação local.") {
			if !strings.Contains(out.String(), text) {
				t.Errorf("faltou %q em %q", text, out.String())
			}
		}
	}
	for _, arg := range []string{"-roseira=erro", "-ponto=qr", "inválido"} {
		var out strings.Builder
		if err := run([]string{arg}, &out); err == nil || strings.Contains(out.String(), "aptas") {
			t.Errorf("aceitou %q", arg)
		}
	}
}
