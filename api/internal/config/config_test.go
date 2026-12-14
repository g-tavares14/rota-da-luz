package config

import (
	"bytes"
	"encoding/base64"
	"net/netip"
	"reflect"
	"strings"
	"testing"
)

// lookupFrom transforma um mapa na função de busca de LoadFrom.
func lookupFrom(env map[string]string) func(string) string {
	return func(key string) string { return env[key] }
}

// devEnv é o mínimo para subir no computador.
func devEnv() map[string]string {
	return map[string]string{"APP_ENV": "development", "DATABASE_URL": "postgres://localhost/test"}
}

// testCPFKey é uma CPF_KEY com o tamanho certo.
var testCPFKey = base64.StdEncoding.EncodeToString(bytes.Repeat([]byte{7}, cpfKeyBytes))

func TestLoadFromUsesDefaults(t *testing.T) {
	env := devEnv()

	cfg, err := LoadFrom(lookupFrom(env))
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}

	checks := []struct{ name, got, want string }{
		{"Env", cfg.Env, "development"},
		{"Port", cfg.Port, "8080"},
		{"DatabaseURL", cfg.DatabaseURL, env["DATABASE_URL"]},
		{"SMSProvider", cfg.SMSProvider, "mailpit"},
		{"SMTPHost", cfg.SMTPHost, "localhost"},
		{"EmailFrom", cfg.EmailFrom, "Rota da Luz <nao-responda@rotadaluz.local>"},
	}
	for _, c := range checks {
		if c.got != c.want {
			t.Errorf("%s = %q, esperado %q", c.name, c.got, c.want)
		}
	}
	if cfg.SMTPPort != 1025 {
		t.Errorf("SMTPPort = %d, esperado 1025", cfg.SMTPPort)
	}
}

func TestLoadFromDrawsCodeSecretInDevelopment(t *testing.T) {
	env := devEnv()

	first, err := LoadFrom(lookupFrom(env))
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}
	second, _ := LoadFrom(lookupFrom(env))

	if !first.RandomCodeSecret || len(first.CodeSecret) < minProdSecretBytes {
		t.Errorf("esperava chave sorteada com %d bytes ou mais, veio %q", minProdSecretBytes, first.CodeSecret)
	}
	if first.CodeSecret == second.CodeSecret {
		t.Error("duas chaves sorteadas iguais")
	}
}

func TestLoadFromFixedCPFKeyInDevelopment(t *testing.T) {
	env := devEnv()

	first, err := LoadFrom(lookupFrom(env))
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}
	second, _ := LoadFrom(lookupFrom(env))

	if !first.DevCPFKey || first.CPFKey == [cpfKeyBytes]byte{} {
		t.Error("esperava a chave fixa de desenvolvimento")
	}
	// Se mudasse a cada vez, os CPFs já gravados não abririam mais.
	if first.CPFKey != second.CPFKey {
		t.Error("a chave de desenvolvimento mudou entre duas subidas")
	}
}

func TestLoadFromCPFKeyErrorHidesValue(t *testing.T) {
	const almostKey = "chave-de-verdade-com-erro-de-digitacao"
	env := devEnv()
	env["CPF_KEY"] = almostKey
	_, err := LoadFrom(lookupFrom(env))
	if err == nil {
		t.Fatal("esperava erro")
	}
	if strings.Contains(err.Error(), almostKey) {
		t.Errorf("o erro mostra a chave: %q", err)
	}
}

func TestLoadFromReadsAllVariables(t *testing.T) {
	env := map[string]string{
		"APP_ENV":          "development",
		"PORT":             "9090",
		"DATABASE_URL":     "postgres://db/rotadaluz",
		"SMS_PROVIDER":     "console",
		"SMTP_HOST":        "smtp.example.com",
		"SMTP_PORT":        "587",
		"SMTP_USERNAME":    "usuario",
		"SMTP_PASSWORD":    "senha-de-teste",
		"EMAIL_FROM":       "contato@example.com",
		"CODE_SECRET":      "chave-de-teste",
		"CPF_KEY":          testCPFKey,
		"TRUSTED_PROXIES":  "10.0.0.0/8, 192.0.2.10,2001:db8::/32",
		"ROUTE_TILES_FILE": "/srv/mapa/rota-da-luz.pmtiles",
	}

	cfg, err := LoadFrom(lookupFrom(env))
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}
	want := Config{
		Env:          "development",
		Port:         "9090",
		DatabaseURL:  "postgres://db/rotadaluz",
		SMSProvider:  "console",
		SMTPHost:     "smtp.example.com",
		SMTPPort:     587,
		SMTPUsername: "usuario",
		SMTPPassword: "senha-de-teste",
		EmailFrom:    "contato@example.com",
		CodeSecret:   "chave-de-teste",
		CPFKey:       [cpfKeyBytes]byte(bytes.Repeat([]byte{7}, cpfKeyBytes)),
		TrustedProxies: []netip.Prefix{
			netip.MustParsePrefix("10.0.0.0/8"),
			netip.MustParsePrefix("192.0.2.10/32"),
			netip.MustParsePrefix("2001:db8::/32"),
		},
		RouteTilesFile: "/srv/mapa/rota-da-luz.pmtiles",
	}
	if !reflect.DeepEqual(cfg, want) {
		t.Errorf("cfg = %+v, esperado %+v", cfg, want)
	}
}

func TestLoadFromRejects(t *testing.T) {
	base := devEnv()
	strongSecret := strings.Repeat("x", minProdSecretBytes)

	cases := []struct {
		name    string
		env     map[string]string
		wantErr string
	}{
		{"sem DATABASE_URL", map[string]string{"DATABASE_URL": ""}, "DATABASE_URL"},
		{"sem APP_ENV", map[string]string{"APP_ENV": ""}, "APP_ENV não definida"},
		{"APP_ENV desconhecido", map[string]string{"APP_ENV": "prod"}, "APP_ENV"},
		{"SMTP_PORT não numérica", map[string]string{"SMTP_PORT": "abc"}, "SMTP_PORT"},
		{"SMTP_PORT fora do intervalo", map[string]string{"SMTP_PORT": "70000"}, "SMTP_PORT"},
		{"SMS_PROVIDER desconhecido", map[string]string{"SMS_PROVIDER": "pombo"}, "SMS_PROVIDER"},
		{
			"produção sem CODE_SECRET",
			map[string]string{"APP_ENV": "production", "SMS_PROVIDER": "zenvia"},
			"CODE_SECRET",
		},
		{
			"produção com CODE_SECRET curta",
			map[string]string{"APP_ENV": "production", "CODE_SECRET": "curta"},
			"CODE_SECRET",
		},
		{"CPF_KEY fora do base64", map[string]string{"CPF_KEY": "não é base64"}, "CPF_KEY"},
		{
			"CPF_KEY curta",
			map[string]string{"CPF_KEY": base64.StdEncoding.EncodeToString(make([]byte, cpfKeyBytes-1))},
			"CPF_KEY",
		},
		{
			"CPF_KEY comprida",
			map[string]string{"CPF_KEY": base64.StdEncoding.EncodeToString(make([]byte, cpfKeyBytes+1))},
			"CPF_KEY",
		},
		{
			"produção sem CPF_KEY",
			map[string]string{"APP_ENV": "production", "CODE_SECRET": strongSecret, "SMS_PROVIDER": "zenvia"},
			"CPF_KEY é obrigatória",
		},
		{
			"produção com SMS no log",
			map[string]string{"APP_ENV": "production", "CODE_SECRET": strongSecret, "CPF_KEY": testCPFKey, "SMS_PROVIDER": "console"},
			"só para desenvolvimento",
		},
		{
			"produção com SMS no Mailpit",
			map[string]string{"APP_ENV": "production", "CODE_SECRET": strongSecret, "CPF_KEY": testCPFKey, "SMS_PROVIDER": "mailpit"},
			"só para desenvolvimento",
		},
		{
			"produção com banco remoto sem TLS",
			map[string]string{"APP_ENV": "production", "CODE_SECRET": strongSecret, "CPF_KEY": testCPFKey, "DATABASE_URL": "postgres://u:p@db.example.com/rdl"},
			"sslmode=verify-full",
		},
		{
			"produção sem SMS_PROVIDER",
			map[string]string{"APP_ENV": "production", "CODE_SECRET": strongSecret, "CPF_KEY": testCPFKey},
			"SMS_PROVIDER",
		},
	}

	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			env := map[string]string{}
			for k, v := range base {
				env[k] = v
			}
			for k, v := range c.env {
				env[k] = v
			}

			_, err := LoadFrom(lookupFrom(env))
			if err == nil {
				t.Fatal("esperava erro")
			}
			if !strings.Contains(err.Error(), c.wantErr) {
				t.Errorf("erro = %q, esperava que falasse de %q", err, c.wantErr)
			}
		})
	}
}

func TestCheckDatabaseTLS(t *testing.T) {
	cases := []struct {
		url    string
		wantOK bool
	}{
		{"postgres://u:p@db.example.com/rdl?sslmode=verify-full", true},
		{"host=db.example.com dbname=rdl sslmode=verify-full", true},
		{"postgres://u:p@localhost/rdl?sslmode=disable", true},
		{"postgres://u:p@127.0.0.1:5432/rdl", true},
		{"postgres://u:p@[::1]:5432/rdl", true},
		{"host=/cloudsql/projeto:regiao:banco dbname=rdl", true},
		{"postgres://u:p@db.example.com/rdl", false}, // prefer: tenta sem TLS
		{"postgres://u:p@db.example.com/rdl?sslmode=disable", false},
		{"postgres://u:p@db.example.com/rdl?sslmode=require", false},
		{"postgres://u:p@db.example.com/rdl?sslmode=verify-ca", false},
		{"postgres://u:p@localhost,db.example.com/rdl", false},
	}
	for _, c := range cases {
		t.Run(c.url, func(t *testing.T) {
			err := checkDatabaseTLS(c.url)
			if (err == nil) != c.wantOK {
				t.Errorf("erro = %v, esperava aceitar = %v", err, c.wantOK)
			}
		})
	}
}

func TestCheckDatabaseTLSHidesPassword(t *testing.T) {
	err := checkDatabaseTLS("postgres://u:senha-secreta@db.example.com:porta/rdl")
	if err == nil {
		t.Fatal("esperava erro")
	}
	if strings.Contains(err.Error(), "senha-secreta") {
		t.Errorf("o erro mostra a senha: %q", err)
	}
}

func TestParseTrustedProxies(t *testing.T) {
	got, err := parseTrustedProxies(" 10.1.2.3/8 ,::ffff:192.0.2.10,, 2001:db8::1 ")
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}
	want := []netip.Prefix{
		netip.MustParsePrefix("10.0.0.0/8"),
		netip.MustParsePrefix("192.0.2.10/32"),
		netip.MustParsePrefix("2001:db8::1/128"),
	}
	if !reflect.DeepEqual(got, want) {
		t.Errorf("proxies = %v, esperado %v", got, want)
	}

	if got, err := parseTrustedProxies(""); err != nil || got != nil {
		t.Errorf("vazia = %v, %v; esperado nenhum proxy", got, err)
	}

	for _, value := range []string{"0.0.0.0/0", "::/0", "10.0.0.0/33", "balanceador", "10.0.0.0/8,proxy"} {
		if _, err := parseTrustedProxies(value); err == nil {
			t.Errorf("%q: esperado erro", value)
		}
	}
}

func TestZenviaProductionOnly(t *testing.T) {
	env := devEnv()
	env["CODE_SECRET"] = strings.Repeat("x", minProdSecretBytes)
	env["CPF_KEY"] = testCPFKey
	env["ZENVIA_API_TOKEN"] = "exemplo"
	env["ZENVIA_FROM"] = "conta"
	cfg, err := LoadFrom(lookupFrom(env))
	if err != nil || cfg.SMSProvider != SMSMailpit || cfg.ZenviaToken != "" {
		t.Fatal("a presença de credenciais não deve ativar o provedor")
	}
	env["SMS_PROVIDER"] = "zenvia"
	if _, err := LoadFrom(lookupFrom(env)); err == nil {
		t.Fatal("aceitou o provedor real em desenvolvimento")
	}
	env["APP_ENV"] = EnvProduction
	cfg, err = LoadFrom(lookupFrom(env))
	if err != nil || cfg.SMSProvider != SMSZenvia || cfg.ZenviaToken != "exemplo" || cfg.ZenviaFrom != "conta" {
		t.Fatalf("configuração de produção recusada: %v", err)
	}
	for _, tc := range []struct{ key, value string }{
		{"ZENVIA_API_TOKEN", ""}, {"ZENVIA_API_TOKEN", " "}, {"ZENVIA_API_TOKEN", "exemplo\r\nX: teste"},
		{"ZENVIA_FROM", ""}, {"ZENVIA_FROM", " "}, {"ZENVIA_FROM", "conta\n"}, {"ZENVIA_FROM", strings.Repeat("x", 65)},
	} {
		old := env[tc.key]
		env[tc.key] = tc.value
		_, err := LoadFrom(lookupFrom(env))
		if err == nil || !strings.Contains(err.Error(), tc.key) || strings.Contains(err.Error(), "exemplo") {
			t.Errorf("erro inválido ao conferir %s", tc.key)
		}
		env[tc.key] = old
	}
}
