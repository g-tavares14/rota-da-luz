package certificate

import (
	"bytes"
	"errors"
	"io"
	"strings"
	"time"

	"codeberg.org/go-pdf/fpdf"
	"rsc.io/qr"
)

const (
	font       = "AtkinsonHyperlegibleNext"
	watermark  = "AMOSTRA SEM VALIDADE"
	sampleName = "Cecília da Conceição de Exemplo"
	center     = 148.5
)

// PDFData contém apenas os campos necessários para o ensaio privado.
type PDFData struct {
	Name, Modality, Issuer, BaseURL, Code, FontDir string
	Start, End, IssuedAt                           time.Time
}

func newPDF(dir string) (*fpdf.Fpdf, error) {
	if strings.TrimSpace(dir) == "" {
		return nil, errors.New("informe CERTIFICATE_FONT_DIR")
	}
	p := fpdf.New("L", "mm", "A4", dir)
	p.AddUTF8Font(font, "", font+"-Regular.ttf")
	p.AddUTF8Font(font, "B", font+"-Bold.ttf")
	if p.Error() != nil {
		return nil, errors.New("fontes do certificado indisponíveis")
	}
	return p, nil
}

// ValidateFontDir resolve as duas fontes do app antes de habilitar o ensaio.
func ValidateFontDir(dir string) error {
	_, err := newPDF(dir)
	return err
}

// SamplePDF mantém a prévia sem código, sem QR e sem dados de entrada.
func SamplePDF(out io.Writer) error {
	d := PDFData{Name: sampleName, FontDir: "../app/assets/fontes", IssuedAt: time.Date(2030, time.July, 16, 0, 0, 0, 0, time.UTC)}
	return d.write(out)
}

// RenderPDF nunca gera documento oficial, mesmo após a aprovação do pedido.
func RenderPDF(d PDFData) ([]byte, error) {
	if !ValidCode(d.Code) || ValidateBaseURL(d.BaseURL) != nil || ValidateIssuer(d.Issuer) != nil ||
		!fitsTemplate(d.Name) || (d.Modality != "walk" && d.Modality != "bike") ||
		d.Start.IsZero() || d.End.Before(d.Start) || d.IssuedAt.IsZero() {
		return nil, errors.New("campos inválidos para o ensaio de emissão")
	}
	var buf bytes.Buffer
	if err := d.write(&buf); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}

func (d PDFData) write(out io.Writer) error {
	p, err := newPDF(d.FontDir)
	if err != nil {
		return err
	}
	p.SetCreationDate(d.IssuedAt.UTC())
	p.SetModificationDate(d.IssuedAt.UTC())
	p.SetCatalogSort(true)
	p.SetTitle(watermark, false)
	p.SetAutoPageBreak(false, 0)
	p.AddPage()
	drawFrame(p)
	p.SetTextColor(17, 17, 17)
	p.SetFont(font, "B", 30)
	centered(p, 69, "Certificado de peregrinação")
	p.SetTextColor(0, 71, 187)
	lines, err := fitName(p, d.Name)
	if err != nil {
		return err
	}
	for i, line := range lines {
		centered(p, 96+float64(2*i-len(lines)+1)*6, line)
	}
	p.SetTextColor(17, 17, 17)
	p.SetFont(font, "", 18)
	mode := "a pé"
	if d.Modality == "bike" {
		mode = "de bicicleta"
	}
	centered(p, 119, "Percurso "+mode+" de Mogi das Cruzes a Aparecida")
	if d.Code == "" {
		centered(p, 129, "De 8 a 16 de julho de 2030")
		p.SetLineWidth(0.7)
		p.Line(center-60, 145, center+60, 145)
		for i := range 9 {
			p.Circle(center+float64(i-4)*15, 145, 2.4, "DF")
		}
		p.SetFont(font, "", 12)
		centered(p, 190, "Dados fictícios. Este modelo não comprova uma caminhada e não permite verificação.")
	} else if err := d.verificationDetails(p); err != nil {
		return err
	}
	p.SetFillColor(255, 208, 0)
	p.Rect(14, 161, 269, 19, "F")
	p.SetFont(font, "B", 22)
	centered(p, 173, watermark)
	return p.Output(out)
}

func (d PDFData) verificationDetails(p *fpdf.Fpdf) error {
	centered(p, 129, "De "+LocalDate(d.Start)+" a "+LocalDate(d.End))
	p.SetFont(font, "", 12)
	issuer := "Emissor de teste: " + d.Issuer
	if p.GetStringWidth(issuer) > 190 {
		p.SetFont(font, "", 9)
	}
	if p.GetStringWidth(issuer) > 190 {
		return errors.New("emissor não cabe no modelo")
	}
	centered(p, 142, issuer)
	p.SetFont(font, "", 12)
	centered(p, 151, "Emissão de teste: "+LocalDate(d.IssuedAt))
	p.SetFont(font, "B", 13)
	centered(p, 190, "Verificação da amostra: "+d.Code)
	code, err := qr.Encode(d.BaseURL+"/v/"+d.Code, qr.M)
	if err != nil {
		return err
	}
	opt := fpdf.ImageOptions{ImageType: "PNG"}
	p.RegisterImageOptionsReader("verificacao", opt, bytes.NewReader(code.PNG()))
	p.ImageOptions("verificacao", 248, 124, 34, 34, false, opt, 0, "")
	return p.Error()
}

func centered(p *fpdf.Fpdf, y float64, text string) {
	p.Text(center-p.GetStringWidth(text)/2, y, text)
}

func drawFrame(p *fpdf.Fpdf) {
	p.SetDrawColor(17, 17, 17)
	p.SetLineWidth(1.2)
	p.Rect(10, 10, 277, 190, "D")
	p.SetDrawColor(0, 71, 187)
	p.SetLineWidth(0.6)
	p.Rect(14, 14, 269, 182, "D")
	p.SetTextColor(222, 230, 245)
	p.SetFont(font, "B", 54)
	p.TransformBegin()
	p.TransformRotate(24, center, 100)
	centered(p, 106, watermark)
	p.TransformEnd()

	// Sol e horizonte do app, com a paleta Sol.
	p.SetFillColor(255, 208, 0)
	p.SetLineCapStyle("round")
	p.SetLineWidth(1.5)
	p.Arc(center, 36, 6, 6, 0, 0, 180, "DF")
	p.Line(center-12, 36, center+12, 36)
	p.Line(center, 26, center, 23)
	p.Line(center-7, 29, center-9, 27)
	p.Line(center+7, 29, center+9, 27)
	p.SetTextColor(0, 71, 187)
	p.SetFont(font, "B", 15)
	centered(p, 47, "ROTA DA LUZ")
}

// Duas linhas no máximo, sem reticências nem cortes de bytes UTF-8.
func fitName(p *fpdf.Fpdf, name string) ([]string, error) {
	for size := 32; size >= 12; size -= 2 {
		p.SetFont(font, "B", float64(size))
		if lines := p.SplitText(name, 240); len(lines) > 0 && len(lines) <= 2 {
			return lines, nil
		}
	}
	return nil, errors.New("o nome não cabe no modelo")
}
