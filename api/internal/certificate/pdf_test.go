package certificate

import (
	"strings"
	"testing"

	"codeberg.org/go-pdf/fpdf"
)

func TestNameFitsWithoutTruncation(t *testing.T) {
	t.Chdir("../..")
	p := fpdf.New("L", "mm", "A4", "../app/assets/fontes")
	p.AddUTF8Font(font, "B", font+"-Bold.ttf")
	if err := p.Error(); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{sampleName, strings.Repeat("Ágata D’Ávila ", 6) + "São José", strings.Repeat("W", 98) + " W"} {
		lines, err := fitName(p, name)
		if err != nil || len(lines) == 0 || len(lines) > 2 {
			t.Fatalf("diagramação fora da área do nome: %q, %v", lines, err)
		}
		if strings.ReplaceAll(strings.Join(lines, ""), " ", "") != strings.ReplaceAll(name, " ", "") {
			t.Fatalf("a quebra perdeu caracteres: %q", lines)
		}
		for _, line := range lines {
			if p.GetStringWidth(line) > 240 {
				t.Errorf("a linha ultrapassa a margem: %q", line)
			}
		}
	}
	if _, err := fitName(p, strings.Repeat("W", 300)); err == nil {
		t.Error("não pode cortar o nome para fazê-lo caber")
	}
}
