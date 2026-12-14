// Package config lê a configuração da API das variáveis de ambiente.
package config

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"encoding/base64"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"

	"github.com/jackc/pgx/v5/pgconn"
)

// Ambientes aceitos em APP_ENV.
const (
	EnvDevelopment = "development"
	EnvProduction  = "production"
)

// Enviadores de SMS aceitos em SMS_PROVIDER.
const (
	// SMSConsole escreve o SMS no log da API.
	SMSConsole = "console"
	// SMSMailpit escreve no log e manda uma cópia para o Mailpit.
	SMSMailpit = "mailpit"
	// SMSZenvia envia códigos reais, só em produção.
	SMSZenvia = "zenvia"
)

// Config guarda o que a API precisa para subir.
type Config struct {
	// Ambiente em que a API roda: "development" ou "production".
	Env string
	// Porta HTTP em que a API escuta.
	Port string
	// Conexão com o PostgreSQL, no formato postgres://...
	DatabaseURL string

	// SMSProvider escolhe o enviador dos códigos do app e do painel.
	SMSProvider string
	// Credencial e remetente da conta de SMS, só em produção.
	ZenviaToken string
	ZenviaFrom  string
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
	// RouteTilesFile é o caminho do mapa offline (PMTiles), de
	// ROUTE_TILES_FILE. Vazia: a API sobe sem mapa
	// (docs/mapa-offline/README.md, seção 4.1).
	RouteTilesFile string
	// Certificates só é definido no laboratório local de desenvolvimento.
	Certificates *CertificateLab
}

// cpfKeyBytes é o tamanho da chave dos CPFs (AES-256).
const cpfKeyBytes = 32

// Valores usados quando a variável de ambiente não está definida.
const (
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
		Env:          lookup("APP_ENV"),
		Port:         valueOrDefault(lookup("PORT"), defaultPort),
		DatabaseURL:  lookup("DATABASE_URL"),
		SMSProvider:  lookup("SMS_PROVIDER"),
		SMTPHost:     valueOrDefault(lookup("SMTP_HOST"), defaultSMTPHost),
		SMTPUsername: lookup("SMTP_USERNAME"),
		SMTPPassword: lookup("SMTP_PASSWORD"),
		EmailFrom:    valueOrDefault(lookup("EMAIL_FROM"), defaultEmailFrom),
		CodeSecret:   lookup("CODE_SECRET"),
		// Só o caminho: o arquivo é aberto e conferido pelo main.
		RouteTilesFile: lookup("ROUTE_TILES_FILE"),
	}

	// Sem padrão de propósito: um deploy que esquecesse a variável subiria
	// em desenvolvimento, com a chave pública dos CPFs e os códigos no log.
	if cfg.Env == "" {
		return Config{}, fmt.Errorf("config: APP_ENV não definida; use %q no computador ou %q no servidor", EnvDevelopment, EnvProduction)
	}
	if cfg.Env != EnvDevelopment && cfg.Env != EnvProduction {
		return Config{}, fmt.Errorf("config: APP_ENV=%q, use %q ou %q", cfg.Env, EnvDevelopment, EnvProduction)
	}
	if err := cfg.readCertificates(lookup); err != nil {
		return Config{}, err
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
		cfg.ZenviaToken = lookup("ZENVIA_API_TOKEN")
		cfg.ZenviaFrom = lookup("ZENVIA_FROM")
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
		return fmt.Errorf("config: em desenvolvimento, use SMS_PROVIDER=%s ou %s", SMSConsole, SMSMailpit)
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
	if err := checkDatabaseTLS(cfg.DatabaseURL); err != nil {
		return err
	}
	switch cfg.SMSProvider {
	case SMSConsole, SMSMailpit:
		return fmt.Errorf("config: SMS_PROVIDER=%q é só para desenvolvimento", cfg.SMSProvider)
	case SMSZenvia:
		return checkZenvia(cfg.ZenviaToken, cfg.ZenviaFrom)
	default:
		return errors.New("config: em produção, use SMS_PROVIDER=zenvia")
	}
}

// Não repetir a credencial nem o remetente nos erros de configuração.
func checkZenvia(token, from string) error {
	if token == "" || strings.ContainsFunc(token, func(r rune) bool { return r < '!' || r > '~' }) {
		return errors.New("config: ZENVIA_API_TOKEN ausente ou inválido")
	}
	if from == "" || strings.TrimSpace(from) != from || strings.ContainsFunc(from, unicode.IsControl) ||
		!utf8.ValidString(from) || utf8.RuneCountInString(from) > 64 {
		return errors.New("config: ZENVIA_FROM precisa ser o identificador da conta de SMS, de 1 a 64 caracteres")
	}
	return nil
}

// checkDatabaseTLS exige, em produção, que a conexão com o banco use TLS e
// confira o certificado e o nome do servidor (sslmode=verify-full). Sem
// isso, quem estiver no caminho lê os dados pessoais e a senha do banco.
// Banco no próprio servidor (localhost ou socket Unix, como o proxy do
// provedor de nuvem) fica de fora: o tráfego não sai da máquina.
func checkDatabaseTLS(databaseURL string) error {
	conn, err := pgconn.ParseConfig(databaseURL)
	if err != nil {
		// Não mostra o erro do pgx: ele pode repetir a senha da URL.
		return errors.New("config: DATABASE_URL não é uma conexão do PostgreSQL válida")
	}
	if localDatabase(conn) || verifiesServer(conn) {
		return nil
	}
	return errors.New("config: em produção, a DATABASE_URL precisa de sslmode=verify-full (TLS conferindo o certificado do banco)")
}

// localDatabase diz se todos os endereços do banco ficam na própria máquina.
func localDatabase(conn *pgconn.Config) bool {
	hosts := []string{conn.Host}
	for _, f := range conn.Fallbacks {
		hosts = append(hosts, f.Host)
	}
	for _, host := range hosts {
		if strings.HasPrefix(host, "/") || host == "localhost" {
			continue
		}
		if addr, err := netip.ParseAddr(host); err == nil && addr.IsLoopback() {
			continue
		}
		return false
	}
	return true
}

// verifiesServer diz se toda tentativa de conexão usa TLS conferindo o
// certificado e o nome do servidor. sslmode=prefer e allow tentam também
// sem TLS (Fallbacks); require e verify-ca não conferem o nome.
func verifiesServer(conn *pgconn.Config) bool {
	tries := []*tls.Config{conn.TLSConfig}
	for _, f := range conn.Fallbacks {
		tries = append(tries, f.TLSConfig)
	}
	for _, t := range tries {
		if t == nil || t.InsecureSkipVerify || t.ServerName == "" {
			return false
		}
	}
	return true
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
