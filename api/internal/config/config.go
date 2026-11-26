// Package config lê a configuração da API das variáveis de ambiente.
package config

import (
	"crypto/rand"
	"errors"
	"fmt"
	"os"
	"strconv"
)

// Ambientes aceitos em APP_ENV.
const (
	EnvDevelopment = "development"
	EnvProduction  = "production"
)

// Enviadores de SMS aceitos em SMS_PROVIDER. Por enquanto só existem os
// falsos, de desenvolvimento.
const (
	// SMSConsole escreve o SMS no log da API.
	SMSConsole = "console"
	// SMSMailpit escreve no log e manda uma cópia para o Mailpit.
	SMSMailpit = "mailpit"
)

// Config guarda o que a API precisa para subir.
type Config struct {
	// Ambiente em que a API roda: "development" ou "production".
	Env string
	// Porta HTTP em que a API escuta.
	Port string
	// Conexão com o PostgreSQL, no formato postgres://...
	DatabaseURL string

	// SMSProvider escolhe o enviador de SMS: "console" ou "mailpit".
	SMSProvider string
	// SMTP para os e-mails (o Mailpit no computador).
	SMTPHost     string
	SMTPPort     int
	SMTPUsername string
	SMTPPassword string
	// EmailFrom é o remetente dos e-mails.
	EmailFrom string
	// CodeSecret é a chave do HMAC dos códigos. Segredo: fica fora do banco.
	CodeSecret string
	// RandomCodeSecret diz que CODE_SECRET estava vazia e a chave foi
	// sorteada agora (só em desenvolvimento).
	RandomCodeSecret bool
}

// Valores usados quando a variável de ambiente não está definida.
const (
	defaultEnv         = EnvDevelopment
	defaultPort        = "8080"
	defaultSMTPHost    = "localhost"
	defaultSMTPPort    = "1025"
	defaultEmailFrom   = "Rota da Luz <nao-responda@rotadaluz.local>"
	defaultDevSMS      = SMSMailpit
	minProdSecretBytes = 32
)

// Load lê a configuração das variáveis de ambiente do processo.
func Load() (Config, error) {
	return LoadFrom(os.Getenv)
}

// LoadFrom lê a configuração usando a função de busca informada.
// Existe separada de Load para os testes não mexerem no ambiente real.
func LoadFrom(lookup func(string) string) (Config, error) {
	cfg := Config{
		Env:          valueOrDefault(lookup("APP_ENV"), defaultEnv),
		Port:         valueOrDefault(lookup("PORT"), defaultPort),
		DatabaseURL:  lookup("DATABASE_URL"),
		SMSProvider:  lookup("SMS_PROVIDER"),
		SMTPHost:     valueOrDefault(lookup("SMTP_HOST"), defaultSMTPHost),
		SMTPUsername: lookup("SMTP_USERNAME"),
		SMTPPassword: lookup("SMTP_PASSWORD"),
		EmailFrom:    valueOrDefault(lookup("EMAIL_FROM"), defaultEmailFrom),
		CodeSecret:   lookup("CODE_SECRET"),
	}

	if cfg.Env != EnvDevelopment && cfg.Env != EnvProduction {
		return Config{}, fmt.Errorf("config: APP_ENV=%q, use %q ou %q", cfg.Env, EnvDevelopment, EnvProduction)
	}
	if cfg.DatabaseURL == "" {
		return Config{}, errors.New("config: DATABASE_URL não definida")
	}

	port, err := strconv.Atoi(valueOrDefault(lookup("SMTP_PORT"), defaultSMTPPort))
	if err != nil || port < 1 || port > 65535 {
		return Config{}, fmt.Errorf("config: SMTP_PORT=%q não é uma porta", lookup("SMTP_PORT"))
	}
	cfg.SMTPPort = port

	if cfg.Env == EnvProduction {
		err = checkProduction(cfg)
	} else {
		err = fillDevelopmentDefaults(&cfg)
	}
	if err != nil {
		return Config{}, err
	}
	return cfg, nil
}

// fillDevelopmentDefaults completa o que falta para rodar no computador.
func fillDevelopmentDefaults(cfg *Config) error {
	cfg.SMSProvider = valueOrDefault(cfg.SMSProvider, defaultDevSMS)
	if cfg.CodeSecret == "" {
		// Sem chave fixa no código: sorteia uma a cada vez que a API sobe.
		// Os códigos pedidos antes de reiniciar deixam de valer, o que não
		// faz falta no computador.
		cfg.CodeSecret = rand.Text() + rand.Text()
		cfg.RandomCodeSecret = true
	}
	if cfg.SMSProvider != SMSConsole && cfg.SMSProvider != SMSMailpit {
		return fmt.Errorf("config: SMS_PROVIDER=%q, use %q ou %q", cfg.SMSProvider, SMSConsole, SMSMailpit)
	}
	return nil
}

// checkProduction recusa o que só serve para desenvolvimento, para o código
// nunca ir parar no log de produção por engano (seção 4.3 da especificação).
func checkProduction(cfg Config) error {
	if len(cfg.CodeSecret) < minProdSecretBytes {
		return fmt.Errorf("config: em produção, CODE_SECRET precisa de pelo menos %d bytes aleatórios", minProdSecretBytes)
	}
	switch cfg.SMSProvider {
	case SMSConsole, SMSMailpit:
		return fmt.Errorf("config: SMS_PROVIDER=%q é só para desenvolvimento; ainda não há provedor de SMS para produção", cfg.SMSProvider)
	default:
		return fmt.Errorf("config: SMS_PROVIDER=%q desconhecido", cfg.SMSProvider)
	}
}

func valueOrDefault(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}
