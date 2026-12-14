// O comando preview-certificate ensaia a triagem ou o PDF sem conta, banco ou rede.
// Só aceita cenários fictícios: nenhum dado de uma pessoa é necessário.
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
	"github.com/g-tavares14/rota-da-luz/api/internal/route"
)

func main() {
	if err := run(os.Args[1:], os.Stdout); err != nil && !errors.Is(err, flag.ErrHelp) {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(2)
	}
}

func run(args []string, out io.Writer) error {
	flags := flag.NewFlagSet("preview-certificate", flag.ContinueOnError)
	flags.SetOutput(out)
	pdf := flags.Bool("pdf", false, "escrever somente o PDF de amostra na saída padrão")
	points := certificate.Points()
	scenarios := make(map[string]*string, len(points))
	for _, point := range points {
		scenarios[point] = flags.String(point, "gps", "gps, qr, manual, flagged, approved, rejected, test ou missing")
	}
	if err := flags.Parse(args); err != nil {
		return err
	}
	if flags.NArg() != 0 {
		return errors.New("informe somente cenários por cidade, como -roseira=manual")
	}
	if *pdf {
		if len(args) != 1 {
			return errors.New("use -pdf sozinho; a amostra é fixa e não avalia os carimbos")
		}
		return certificate.SamplePDF(out)
	}
	account := uuid.NewV7()
	var passages []certificate.Passage
	for _, point := range points {
		scenario := *scenarios[point]
		if scenario == "missing" {
			continue
		}
		p := certificate.Passage{AccountID: account, RouteSlug: route.MainSlug,
			PointSlug: point, IsFinal: point == "aparecida", Method: "gps"}
		switch scenario {
		case "gps", "qr", "manual":
			p.Method = scenario
			p.NeedsReview = scenario == "manual"
		case "flagged":
			p.NeedsReview = true
		case "approved", "rejected":
			p.NeedsReview, p.Decision = true, scenario
		case "test":
			p.Provisional = true
		default:
			return fmt.Errorf("cenário inválido para %s; consulte -help", point)
		}
		passages = append(passages, p)
	}
	fmt.Fprintln(out, "Simulação local. Nenhum pedido criado ou certificado emitido.")
	issues := certificate.Evaluate(account, passages)
	if len(issues) == 0 {
		fmt.Fprintln(out, "Nove cidades aptas para liberação automática.")
		return nil
	}
	fmt.Fprintln(out, "Encaminhar para revisão:")
	for _, issue := range issues {
		fmt.Fprintf(out, "  %s: %s\n", issue.Point, issue.Reason)
	}
	return nil
}
