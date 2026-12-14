package main

import (
	"errors"
	"fmt"
	"io"
	"time"

	"codeberg.org/go-pdf/fpdf"
)

const (
	font       = "AtkinsonHyperlegibleNext"
	watermark  = "AMOSTRA SEM VALIDADE"
	sampleName = "Cecília da Conceição de Exemplo"
	center     = 148.5 // Centro da folha A4 em paisagem, em mm.
)

// A amostra só existe neste comando. Não há campo para trocar a identidade,
// emitir um documento ou consultar uma conta.
func samplePDF(out io.Writer) error {
	p := fpdf.New("L", "mm", "A4", "../app/assets/fontes")
	p.AddUTF8Font(font, "", font+"-Regular.ttf")
	p.AddUTF8Font(font, "B", font+"-Bold.ttf")
	if err := p.Error(); err != nil {
		return fmt.Errorf("fontes indisponíveis; execute o comando na pasta api: %w", err)
	}
	// Datas e ordem fixas para comparar duas execuções do mesmo ensaio.
	date := time.Date(2030, time.July, 16, 0, 0, 0, 0, time.UTC)
	p.SetCreationDate(date)
	p.SetModificationDate(date)
	p.SetCatalogSort(true)
	p.SetTitle(watermark, false)
	p.SetAutoPageBreak(false, 0)
	p.AddPage()
	drawFrame(p)

	p.SetTextColor(17, 17, 17)
	p.SetFont(font, "B", 30)
	centered(p, 69, "Certificado de peregrinação")
	p.SetTextColor(0, 71, 187)
	lines, err := fitName(p, sampleName)
	if err != nil {
		return err
	}
	for i, line := range lines {
		centered(p, 96+float64(2*i-len(lines)+1)*6, line)
	}
	p.SetTextColor(17, 17, 17)
	p.SetFont(font, "", 18)
	centered(p, 119, "Percurso a pé de Mogi das Cruzes a Aparecida")
	centered(p, 129, "De 8 a 16 de julho de 2030")
	p.SetLineWidth(0.7)
	p.Line(center-60, 145, center+60, 145)
	for i := range 9 {
		p.Circle(center+float64(i-4)*15, 145, 2.4, "DF")
	}
	p.SetFillColor(255, 208, 0)
	p.Rect(14, 161, 269, 19, "F")
	p.SetFont(font, "B", 22)
	centered(p, 173, watermark)
	p.SetFont(font, "", 12)
	centered(p, 190, "Dados fictícios. Este modelo não comprova uma caminhada e não permite verificação.")
	return p.Output(out)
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
