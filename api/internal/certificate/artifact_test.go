package certificate

import (
	"bytes"
	"os/exec"
	"strings"
	"testing"
	"time"
)

func TestArtifactInputs(t *testing.T) {
	code := NewCode()
	if !ValidCode(code) || code == NewCode() || ValidCode(strings.Repeat("g", 32)) || ValidCode(code+" ") {
		t.Fatal("código fora do formato")
	}
	for _, url := range []string{"https://exemplo.invalid", "https://localhost:8443", "https://127.0.0.1"} {
		if err := ValidateBaseURL(url); err != nil {
			t.Error(err)
		}
	}
	for _, url := range []string{"", "http://a", "https://", "https://a/", "https://a:/", "https://a:0", "https://a:65536",
		"https://u@a", "https://a?", "https://a#", "https://a:", "https://a/x", "https://a..b", "https://-a.invalid", "https://a%3Fx", "https://é.invalid"} {
		if ValidateBaseURL(url) == nil {
			t.Errorf("origem inválida aceita: %q", url)
		}
	}
	for _, issuer := range []string{"", " x", "teste\ncom salto", strings.Repeat("B", 101), "não coberto 🚲"} {
		if ValidateIssuer(issuer) == nil {
			t.Errorf("emissor inválido aceito: %q", issuer)
		}
	}
	if ValidateFontDir("") == nil || ValidateFontDir(t.TempDir()) == nil || ValidateFontDir("../../../app/assets/fontes") != nil {
		t.Error("a API precisa das duas fontes")
	}
}

func TestArtifactPDF(t *testing.T) {
	at := time.Date(2030, 7, 17, 1, 0, 0, 0, time.UTC)
	d := PDFData{Name: sampleName, Modality: "bike", Issuer: "Associação de Exemplo", BaseURL: "https://exemplo.invalid", Code: NewCode(),
		FontDir: "../../../app/assets/fontes", Start: at.AddDate(0, 0, -8), End: at, IssuedAt: at}
	data, err := RenderPDF(d)
	if err != nil {
		t.Fatal(err)
	}
	again, err := RenderPDF(d)
	if err != nil || !bytes.Equal(again, data) || bytes.Count(data, []byte("/Type /Page\n")) != 1 ||
		!bytes.Contains(data, []byte("/Subtype /Image")) || bytes.Contains(data, []byte("/URI")) {
		t.Fatal("documento não reprodutível, sem QR ou com navegação automática")
	}
	if _, err := exec.LookPath("pdftotext"); err == nil {
		cmd := exec.CommandContext(t.Context(), "pdftotext", "-raw", "-", "-")
		cmd.Stdin = bytes.NewReader(data)
		text, err := cmd.Output()
		if err != nil || bytes.Count(text, []byte(watermark)) != 2 {
			t.Fatal("erro ao ler texto e avisos do documento")
		}
		for _, want := range []string{sampleName, "de bicicleta", d.Issuer, d.Code, "De 08/07/2030 a 16/07/2030", "Emissão de teste: 16/07/2030"} {
			if !bytes.Contains(text, []byte(want)) {
				t.Fatal("dados incorretos no PDF")
			}
		}
	}
	d.Name = "sem\nquebra"
	if _, err := RenderPDF(d); err == nil {
		t.Error("formato de nome inválido")
	}
	d.Name = sampleName
	d.FontDir = t.TempDir()
	if _, err := RenderPDF(d); err == nil {
		t.Error("sem fonte não deve haver PDF")
	}
}
