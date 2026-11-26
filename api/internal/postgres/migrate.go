package postgres

import (
	"context"
	"fmt"
	"io/fs"
	"log/slog"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/jackc/pgx/v5/stdlib"
	"github.com/pressly/goose/v3"
	"github.com/pressly/goose/v3/lock"
)

// Migrate aplica as migrações que ainda não rodaram no banco.
//
// Usa uma trava de sessão do PostgreSQL (advisory lock): se duas instâncias
// da API subirem juntas, uma espera a outra terminar.
func Migrate(ctx context.Context, pool *pgxpool.Pool, migrations fs.FS, log *slog.Logger) error {
	db := stdlib.OpenDBFromPool(pool)
	defer db.Close()

	locker, err := lock.NewPostgresSessionLocker()
	if err != nil {
		return fmt.Errorf("postgres: trava das migrações: %w", err)
	}
	provider, err := goose.NewProvider(goose.DialectPostgres, db, migrations, goose.WithSessionLocker(locker))
	if err != nil {
		return fmt.Errorf("postgres: migrações: %w", err)
	}

	results, err := provider.Up(ctx)
	if err != nil {
		return fmt.Errorf("postgres: migração falhou: %w", err)
	}
	for _, r := range results {
		log.Info("migração aplicada", slog.String("file", r.Source.Path), slog.Int64("duration_ms", r.Duration.Milliseconds()))
	}
	return nil
}
