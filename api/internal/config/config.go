// Package config lê a configuração da API das variáveis de ambiente.
package config

import (
	"errors"
	"os"
)

// Config guarda o que a API precisa para subir.
type Config struct {
	// Ambiente em que a API roda: "development" ou "production".
	Env string
	// Porta HTTP em que a API escuta.
	Port string
	// Conexão com o PostgreSQL, no formato postgres://...
	DatabaseURL string
}

// Valores usados quando a variável de ambiente não está definida.
const (
	defaultEnv  = "development"
	defaultPort = "8080"
)

// Load lê a configuração das variáveis de ambiente do processo.
func Load() (Config, error) {
	return LoadFrom(os.Getenv)
}

// LoadFrom lê a configuração usando a função de busca informada.
// Existe separada de Load para os testes não mexerem no ambiente real.
func LoadFrom(lookup func(string) string) (Config, error) {
	cfg := Config{
		Env:         valueOrDefault(lookup("APP_ENV"), defaultEnv),
		Port:        valueOrDefault(lookup("PORT"), defaultPort),
		DatabaseURL: lookup("DATABASE_URL"),
	}
	if cfg.DatabaseURL == "" {
		return Config{}, errors.New("config: DATABASE_URL não definida")
	}
	return cfg, nil
}

func valueOrDefault(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}
