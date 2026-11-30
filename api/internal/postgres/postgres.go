// Package postgres abre a conexão com o banco PostgreSQL/PostGIS.
package postgres

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

// Valores padrão do pool quando a DATABASE_URL não define os parâmetros
// pool_* explicitamente. Sem pool_max_conns, o pgx usa max(4, NumCPU), que
// satura cedo em rajadas de leitura.
const (
	connectTimeout             = 5 * time.Second
	defaultPoolMaxConns        = 32
	defaultPoolMaxConnLifetime = 30 * time.Minute
	defaultPoolMaxConnIdleTime = 5 * time.Minute
)

// Connect cria o pool de conexões e confere com um Ping que o banco responde.
// Quem chama deve fechar o pool com Close ao terminar.
func Connect(ctx context.Context, url string) (*pgxpool.Pool, error) {
	cfg, err := parsePoolConfig(url)
	if err != nil {
		return nil, err
	}
	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, fmt.Errorf("postgres: criar pool: %w", err)
	}

	pingCtx, cancel := context.WithTimeout(ctx, connectTimeout)
	defer cancel()
	if err := pool.Ping(pingCtx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("postgres: banco não respondeu: %w", err)
	}
	return pool, nil
}

// parsePoolConfig lê a DATABASE_URL e aplica os padrões de tamanho e tempo de
// vida do pool quando não vieram na string de conexão.
func parsePoolConfig(connString string) (*pgxpool.Config, error) {
	cfg, err := pgxpool.ParseConfig(connString)
	if err != nil {
		return nil, fmt.Errorf("postgres: configuração inválida: %w", err)
	}
	if !hasConnParam(connString, "pool_max_conns") {
		cfg.MaxConns = defaultPoolMaxConns
	}
	if !hasConnParam(connString, "pool_max_conn_lifetime") {
		cfg.MaxConnLifetime = defaultPoolMaxConnLifetime
	}
	if !hasConnParam(connString, "pool_max_conn_idle_time") {
		cfg.MaxConnIdleTime = defaultPoolMaxConnIdleTime
	}
	return cfg, nil
}

// hasConnParam diz se o parâmetro name= aparece na URL ou na DSN em chave=valor.
func hasConnParam(connString, name string) bool {
	target := name + "="
	for i := 0; i < len(connString); {
		pos := strings.Index(connString[i:], target)
		if pos < 0 {
			return false
		}
		start := i + pos
		if start == 0 || connString[start-1] == '?' || connString[start-1] == '&' || connString[start-1] == ' ' {
			return true
		}
		i = start + len(target)
	}
	return false
}
