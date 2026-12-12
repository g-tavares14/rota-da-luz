// Comando import-route grava a rota no banco: a linha do GPX, as etapas, os
// pontos de carimbo e, na rota provisória, os apoios hipotéticos
// (docs/rota/README.md e decisão 0027).
//
// Uso, dentro de api/:
//
//	go run ./cmd/import-route -manifest data/rota-provisoria/rota.json
//
// O manifesto (JSON) diz qual é a rota, se é provisória, onde está o GPX
// (relativo ao manifesto), os pontos de carimbo e as etapas. A conexão com o
// banco vem da DATABASE_URL, e as migrações que faltam são aplicadas antes.
// Importar o mesmo arquivo de novo não muda nada.
package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"

	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

func main() {
	log := slog.New(slog.NewTextHandler(os.Stderr, nil))
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	if err := run(ctx, os.Args[1:], os.Getenv, log); err != nil {
		log.Error("a importação da rota falhou", slog.Any("error", err))
		stop()
		os.Exit(1)
	}
}

func run(ctx context.Context, args []string, getenv func(string) string, log *slog.Logger) error {
	flags := flag.NewFlagSet("import-route", flag.ContinueOnError)
	flags.SetOutput(io.Discard)
	manifestPath := flags.String("manifest", "", "manifesto da rota (JSON); o GPX fica ao lado dele")
	replace := flags.Bool("replace-stamp-points", false,
		"troca os pontos de carimbo do banco pelos do manifesto (só sem carimbos dados)")
	if err := flags.Parse(args); err != nil {
		return fmt.Errorf("argumentos: %w", err)
	}
	if *manifestPath == "" {
		return errors.New("diga o manifesto com -manifest (ex.: data/rota-provisoria/rota.json)")
	}
	databaseURL := getenv("DATABASE_URL")
	if databaseURL == "" {
		return errors.New("DATABASE_URL não definida")
	}

	in, err := readImport(*manifestPath)
	if err != nil {
		return err
	}
	in.ReplaceStampPoints = *replace

	db, err := postgres.Connect(ctx, databaseURL)
	if err != nil {
		return err
	}
	defer db.Close()
	if err := postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		return err
	}

	res, err := postgres.NewRoutes(db).Import(ctx, in)
	if err != nil {
		return err
	}
	logResult(log, in, res)
	return nil
}

// readImport lê o manifesto e o GPX que ele aponta e calcula o SHA-256 do GPX.
func readImport(manifestPath string) (route.Import, error) {
	f, err := os.Open(manifestPath) // #nosec G304 -- caminho dado por quem roda o comando
	if err != nil {
		return route.Import{}, fmt.Errorf("abrir o manifesto: %w", err)
	}
	defer f.Close()
	m, err := route.ParseManifest(f)
	if err != nil {
		return route.Import{}, err
	}

	gpxPath := filepath.Join(filepath.Dir(manifestPath), m.GPXFile)
	data, err := os.ReadFile(gpxPath) // #nosec G304 -- caminho dado pelo manifesto de quem roda o comando
	if err != nil {
		return route.Import{}, fmt.Errorf("abrir o GPX: %w", err)
	}
	line, err := route.ParseGPX(bytes.NewReader(data))
	if err != nil {
		return route.Import{}, err
	}
	sum := sha256.Sum256(data)
	return route.Import{
		Manifest:     m,
		Line:         line,
		SourceFile:   filepath.Base(gpxPath),
		SourceSHA256: hex.EncodeToString(sum[:]),
	}, nil
}

func logResult(log *slog.Logger, in route.Import, res route.ImportResult) {
	attrs := []any{
		slog.String("route", in.Manifest.Slug),
		slog.Int("version", res.Version),
		slog.Bool("provisional", in.Manifest.IsProvisional()),
		slog.Int("length_m", res.LengthM),
		slog.Int("gpx_points", len(in.Line)),
		slog.Int("line_points", res.LinePoints),
		slog.Int("stages", len(res.Stages)),
		slog.Int("stamp_points", res.StampPoints),
		slog.Int("pois", res.POIs),
		slog.Int("hypothetical_pois", res.HypotheticalPOIs),
	}
	switch {
	case res.Created:
		log.Info("rota criada", attrs...)
	case res.Changed:
		log.Info("rota atualizada", attrs...)
	default:
		log.Info("nada mudou: a rota no banco já é a deste arquivo", attrs...)
	}
	for _, s := range res.Stages {
		log.Info("etapa",
			slog.Int("number", s.Number),
			slog.String("from", s.StartTown),
			slog.String("to", s.EndTown),
			slog.Int("start_m", s.StartM),
			slog.Int("end_m", s.EndM),
			slog.Int("ascent_m", s.AscentM),
			slog.Int("min_alt_m", s.MinAltM),
			slog.Int("max_alt_m", s.MaxAltM),
		)
	}
	if in.Manifest.IsProvisional() {
		log.Warn("rota provisória: traçado, pontos de carimbo e apoios aproximados; troque pelos oficiais antes de produção (docs/rota/README.md, seção 2.4)")
	}
}
