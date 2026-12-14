package main

import (
	"bytes"
	"errors"
	"io"
	"os/exec"
	"strings"
	"testing"

	"codeberg.org/go-pdf/fpdf"
)

func TestPDFPreview(t *testing.T) {
	t.Chdir("../..")
	var first, second bytes.Buffer
	for _, out := range []*bytes.Buffer{&first, &second} {
		if err := run([]string{"-pdf"}, out); err != nil {
			t.Fatal(err)
		}
	}
	if !bytes.Equal(first.Bytes(), second.Bytes()) {
		t.Fatal("o mesmo ensaio gerou PDFs diferentes")
	}
	pdf := first.String()
	if !strings.HasPrefix(pdf, "%PDF-") || !strings.HasSuffix(strings.TrimSpace(pdf), "%%EOF") ||
		strings.Count(pdf, "/Type /Page\n") != 1 || strings.Count(pdf, "/FontFile2") != 2 ||
		!strings.Contains(pdf, "/Title (AMOSTRA SEM VALIDADE)") || strings.Contains(pdf, "/URI") {
		t.Fatal("a amostra precisa de uma página, título de aviso, fontes incorporadas e nenhum link")
	}
	if err := samplePDF(failedWriter{}); !errors.Is(err, io.ErrClosedPipe) {
		t.Errorf("falha de gravação não propagada: %v", err)
	}
}

// Com Poppler instalado, confere o texto da página, não só os metadados.
func TestPDFText(t *testing.T) {
	if _, err := exec.LookPath("pdftotext"); err != nil {
		t.Skip("pdftotext não instalado")
	}
	t.Chdir("../..")
	var pdf bytes.Buffer
	if err := run([]string{"-pdf"}, &pdf); err != nil {
		t.Fatal(err)
	}
	cmd := exec.CommandContext(t.Context(), "pdftotext", "-raw", "-", "-")
	cmd.Stdin = &pdf
	text, err := cmd.Output()
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Count(text, []byte("AMOSTRA SEM VALIDADE")) != 2 || !bytes.Contains(text, []byte(sampleName)) ||
		!bytes.Contains(text, []byte("Certificado de peregrinação")) || !bytes.Contains(text, []byte("a pé")) {
		t.Errorf("faltou aviso ou texto acentuado na amostra: %s", text)
	}
}

type failedWriter struct{}

func (failedWriter) Write([]byte) (int, error) { return 0, io.ErrClosedPipe }

func TestPDFPreviewRefusesInput(t *testing.T) {
	t.Chdir("../..")
	for _, args := range [][]string{
		{"-pdf", "nome"}, {"-pdf", "-nome=Exemplo"}, {"-pdf", "-roseira=test"}, {"-aparecida=gps", "-pdf"},
	} {
		var out bytes.Buffer
		if err := run(args, &out); err == nil || strings.Contains(out.String(), "%PDF-") {
			t.Errorf("gerou amostra com entrada inválida: %v", args)
		}
	}
	t.Chdir(t.TempDir())
	var out bytes.Buffer
	if err := run([]string{"-pdf"}, &out); err == nil || out.Len() != 0 {
		t.Fatal("não deveria gerar amostra sem as fontes")
	}
}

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
