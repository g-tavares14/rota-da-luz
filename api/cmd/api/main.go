// Comando api sobe a API da Rota da Luz.
//
// Lê a configuração do ambiente (veja .env.example), conecta no PostgreSQL,
// aplica as migrações e atende HTTP até receber Ctrl+C ou SIGTERM.
package main

import (
	"context"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"github.com/g-tavares14/rota-da-luz/api/internal/config"
	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stdout, nil))

	if err := run(log); err != nil {
		log.Error("a API parou com erro", slog.Any("error", err))
		os.Exit(1)
	}
}

func run(log *slog.Logger) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	cfg, err := config.Load()
	if err != nil {
		return err
	}
	log = log.With(slog.String("env", cfg.Env))

	db, err := postgres.Connect(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer db.Close()
	log.Info("conectado ao banco")

	if err := postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		return err
	}

	router := httpapi.NewRouter(db, log)
	return httpapi.Run(ctx, ":"+cfg.Port, router, log)
}
