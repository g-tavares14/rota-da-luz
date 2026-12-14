package httpapi

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"time"
	_ "time/tzdata" // Brasília também na imagem mínima, sem zoneinfo do sistema.
	"unicode"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
)

const csvHeader = "\ufeffPeregrino;Modalidade;Cadastro;Carimbos oficiais;Registros de teste"
const csvTimeout = 2 * time.Minute

type pilgrimSource func(context.Context, string, func(postgres.PilgrimExport) error) error

func pilgrimCSV(read pilgrimSource, log *slog.Logger) protectedPanel {
	return func(w http.ResponseWriter, r *http.Request, _ postgres.PanelUser) {
		q := r.URL.Query().Get("q")
		if len(q) > 400 {
			writeError(w, log, 400, "invalid_request", msgInvalidRequest)
			return
		}
		zone, err := time.LoadLocation("America/Sao_Paulo")
		if err != nil {
			writeInternalError(w, r, log, "falha ao obter o fuso do painel", err)
			return
		}
		end := time.Now().Add(csvTimeout)
		ctx, cancel := context.WithDeadline(r.Context(), end)
		defer cancel()
		if err := http.NewResponseController(w).SetWriteDeadline(end); err != nil && !errors.Is(err, http.ErrNotSupported) {
			writeInternalError(w, r, log, "falha ao definir prazo do CSV", err)
			return
		}

		started := false
		start := func() error {
			w.Header().Set("Content-Type", "text/csv; charset=utf-8")
			w.Header().Set("Content-Disposition", `attachment; filename="peregrinos.csv"`)
			w.Header().Set("X-Content-Type-Options", "nosniff")
			started = true
			_, err := io.WriteString(w, csvHeader)
			return err
		}
		if r.Method != http.MethodHead {
			err = read(ctx, strings.TrimSpace(q), func(item postgres.PilgrimExport) error {
				if err := ctx.Err(); err != nil {
					return err
				}
				if !started {
					if err := start(); err != nil {
						return err
					}
				}
				return writePilgrim(w, item, zone)
			})
		}
		if err == nil && !started {
			err = start()
		}
		if err == nil {
			return
		}
		if !started {
			writeInternalError(w, r, log, "falha ao consultar os peregrinos", err)
			return
		}
		// Não completar a resposta nem anexar um JSON de erro a um CSV parcial.
		// O fetch rejeita a leitura do corpo e o painel não salva o arquivo.
		log.WarnContext(ctx, "exportação de peregrinos interrompida")
		panic(http.ErrAbortHandler)
	}
}

func writePilgrim(w io.Writer, item postgres.PilgrimExport, zone *time.Location) error {
	name := item.Name
	trimmed := strings.TrimLeftFunc(name, func(r rune) bool { return unicode.IsSpace(r) || r == '\ufeff' })
	if trimmed != "" && strings.IndexByte("=+@-", trimmed[0]) >= 0 {
		name = "'" + name
	}
	mode := "A pé"
	if item.Mode == "bike" {
		mode = "Bicicleta"
	}
	_, err := fmt.Fprintf(w, "\r\n\"%s\";%s;%s;%d;%d", strings.ReplaceAll(name, `"`, `""`), mode, item.CreatedAt.In(zone).Format("02/01/2006, 15:04"), item.Official, item.Tests)
	return err
}
