// Package postgres abre a conexão com o banco PostgreSQL/PostGIS.
package postgres

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

// connectTimeout limita a espera pelo primeiro Ping ao subir a API.
const connectTimeout = 5 * time.Second

// Connect cria o pool de conexões e confere com um Ping que o banco responde.
// Quem chama deve fechar o pool com Close ao terminar.
func Connect(ctx context.Context, url string) (*pgxpool.Pool, error) {
	pool, err := pgxpool.New(ctx, url)
	if err != nil {
		return nil, fmt.Errorf("postgres: configuração inválida: %w", err)
	}

	pingCtx, cancel := context.WithTimeout(ctx, connectTimeout)
	defer cancel()
	if err := pool.Ping(pingCtx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("postgres: banco não respondeu: %w", err)
	}
	return pool, nil
}
