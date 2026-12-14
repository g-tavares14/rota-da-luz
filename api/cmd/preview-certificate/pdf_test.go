package main

import (
	"bytes"
	"errors"
	"io"
	"os/exec"
	"strings"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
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
	if err := certificate.SamplePDF(failedWriter{}); !errors.Is(err, io.ErrClosedPipe) {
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
	if bytes.Count(text, []byte("AMOSTRA SEM VALIDADE")) != 2 || !bytes.Contains(text, []byte("Cecília da Conceição de Exemplo")) ||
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
