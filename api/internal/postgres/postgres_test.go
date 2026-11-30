package postgres

import (
	"testing"
	"time"
)

func TestParsePoolConfigDefaults(t *testing.T) {
	cfg, err := parsePoolConfig("postgres://rotadaluz:rotadaluz@localhost:5432/rotadaluz?sslmode=disable")
	if err != nil {
		t.Fatalf("parsePoolConfig: %v", err)
	}
	if cfg.MaxConns != defaultPoolMaxConns {
		t.Errorf("MaxConns = %d, esperado %d", cfg.MaxConns, defaultPoolMaxConns)
	}
	if cfg.MaxConnLifetime != defaultPoolMaxConnLifetime {
		t.Errorf("MaxConnLifetime = %v, esperado %v", cfg.MaxConnLifetime, defaultPoolMaxConnLifetime)
	}
	if cfg.MaxConnIdleTime != defaultPoolMaxConnIdleTime {
		t.Errorf("MaxConnIdleTime = %v, esperado %v", cfg.MaxConnIdleTime, defaultPoolMaxConnIdleTime)
	}
}

func TestParsePoolConfigRespectsExplicitParams(t *testing.T) {
	cfg, err := parsePoolConfig("postgres://rotadaluz:rotadaluz@localhost:5432/rotadaluz?sslmode=disable&pool_max_conns=8&pool_max_conn_lifetime=10m&pool_max_conn_idle_time=2m")
	if err != nil {
		t.Fatalf("parsePoolConfig: %v", err)
	}
	if cfg.MaxConns != 8 {
		t.Errorf("MaxConns = %d, esperado 8", cfg.MaxConns)
	}
	if cfg.MaxConnLifetime != 10*time.Minute {
		t.Errorf("MaxConnLifetime = %v, esperado 10m", cfg.MaxConnLifetime)
	}
	if cfg.MaxConnIdleTime != 2*time.Minute {
		t.Errorf("MaxConnIdleTime = %v, esperado 2m", cfg.MaxConnIdleTime)
	}
}

func TestParsePoolConfigInvalidURL(t *testing.T) {
	if _, err := parsePoolConfig("://invalida"); err == nil {
		t.Error("esperado erro para URL inválida")
	}
}
