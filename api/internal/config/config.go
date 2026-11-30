// Package config lê a configuração da API das variáveis de ambiente.
package config

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"strconv"
	"strings"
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
	// CPFKey é a chave que cifra os CPFs. Segredo: fica fora do banco, e
	// sem ela os CPFs guardados não abrem mais.
	CPFKey [cpfKeyBytes]byte
	// DevCPFKey diz que CPF_KEY estava vazia e vale a chave fixa de
	// desenvolvimento.
	DevCPFKey bool
	// TrustedProxies são os proxies da frente (o balanceador), de
	// TRUSTED_PROXIES. Só deles a API aceita o X-Forwarded-For (decisão
	// 0023). Vazia: vale o endereço da conexão.
	TrustedProxies []netip.Prefix
}

// cpfKeyBytes é o tamanho da chave dos CPFs (AES-256).
const cpfKeyBytes = 32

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

	if cfg.TrustedProxies, err = parseTrustedProxies(lookup("TRUSTED_PROXIES")); err != nil {
		return Config{}, err
	}

	if cpfKey := lookup("CPF_KEY"); cpfKey != "" {
		if cfg.CPFKey, err = parseCPFKey(cpfKey); err != nil {
			return Config{}, err
		}
	} else {
		cfg.DevCPFKey = true
	}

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
	if cfg.DevCPFKey {
		// Esta não pode ser sorteada como a de cima: os CPFs gravados antes
		// de reiniciar a API não abririam mais. Como é pública, só serve no
		// computador.
		cfg.CPFKey = sha256.Sum256([]byte("rota-da-luz: chave dos CPFs só para desenvolvimento"))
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
	if cfg.DevCPFKey {
		return fmt.Errorf("config: em produção, CPF_KEY é obrigatória: %d bytes aleatórios em base64", cpfKeyBytes)
	}
	switch cfg.SMSProvider {
	case SMSConsole, SMSMailpit:
		return fmt.Errorf("config: SMS_PROVIDER=%q é só para desenvolvimento; ainda não há provedor de SMS para produção", cfg.SMSProvider)
	default:
		return fmt.Errorf("config: SMS_PROVIDER=%q desconhecido", cfg.SMSProvider)
	}
}

// parseCPFKey lê a chave dos CPFs em base64. O erro não mostra o valor, que
// pode ser a chave de verdade com um erro de digitação.
func parseCPFKey(text string) ([cpfKeyBytes]byte, error) {
	key, err := base64.StdEncoding.DecodeString(text)
	if err != nil || len(key) != cpfKeyBytes {
		return [cpfKeyBytes]byte{}, fmt.Errorf("config: CPF_KEY precisa ter %d bytes em base64 (openssl rand -base64 %d)", cpfKeyBytes, cpfKeyBytes)
	}
	return [cpfKeyBytes]byte(key), nil
}

func valueOrDefault(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}

// parseTrustedProxies lê TRUSTED_PROXIES: endereços (192.0.2.10) e redes
// (10.0.0.0/8) separados por vírgula. Recusa uma rede que cobre a internet
// inteira (0.0.0.0/0 ou ::/0): confiar em todo mundo deixaria qualquer um
// inventar o IP pelo cabeçalho e fugir do limite.
func parseTrustedProxies(value string) ([]netip.Prefix, error) {
	var proxies []netip.Prefix
	for item := range strings.SplitSeq(value, ",") {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		var prefix netip.Prefix
		if strings.Contains(item, "/") {
			p, err := netip.ParsePrefix(item)
			if err != nil {
				return nil, fmt.Errorf("config: TRUSTED_PROXIES tem %q, que não é uma rede", item)
			}
			prefix = p.Masked()
		} else {
			addr, err := netip.ParseAddr(item)
			if err != nil {
				return nil, fmt.Errorf("config: TRUSTED_PROXIES tem %q, que não é um IP", item)
			}
			addr = addr.Unmap()
			prefix = netip.PrefixFrom(addr, addr.BitLen())
		}
		if prefix.Bits() == 0 {
			return nil, fmt.Errorf("config: TRUSTED_PROXIES não pode confiar na internet inteira (%s)", item)
		}
		proxies = append(proxies, prefix)
	}
	return proxies, nil
}
