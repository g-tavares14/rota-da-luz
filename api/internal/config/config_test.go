package config

import (
	"bytes"
	"encoding/base64"
	"strings"
	"testing"
)

// lookupFrom transforma um mapa na função de busca de LoadFrom.
func lookupFrom(env map[string]string) func(string) string {
	return func(key string) string { return env[key] }
}

// testCPFKey é uma CPF_KEY com o tamanho certo.
var testCPFKey = base64.StdEncoding.EncodeToString(bytes.Repeat([]byte{7}, cpfKeyBytes))

func TestLoadFromUsesDefaults(t *testing.T) {
	env := map[string]string{"DATABASE_URL": "postgres://localhost/test"}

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
	env := map[string]string{"DATABASE_URL": "postgres://localhost/test"}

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
	env := map[string]string{"DATABASE_URL": "postgres://localhost/test"}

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
	_, err := LoadFrom(lookupFrom(map[string]string{
		"DATABASE_URL": "postgres://localhost/test",
		"CPF_KEY":      almostKey,
	}))
	if err == nil {
		t.Fatal("esperava erro")
	}
	if strings.Contains(err.Error(), almostKey) {
		t.Errorf("o erro mostra a chave: %q", err)
	}
}

func TestLoadFromReadsAllVariables(t *testing.T) {
	env := map[string]string{
		"APP_ENV":       "development",
		"PORT":          "9090",
		"DATABASE_URL":  "postgres://db/rotadaluz",
		"SMS_PROVIDER":  "console",
		"SMTP_HOST":     "smtp.example.com",
		"SMTP_PORT":     "587",
		"SMTP_USERNAME": "usuario",
		"SMTP_PASSWORD": "senha-de-teste",
		"EMAIL_FROM":    "contato@example.com",
		"CODE_SECRET":   "chave-de-teste",
		"CPF_KEY":       testCPFKey,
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
	}
	if cfg != want {
		t.Errorf("cfg = %+v, esperado %+v", cfg, want)
	}
}

func TestLoadFromRejects(t *testing.T) {
	base := map[string]string{"DATABASE_URL": "postgres://localhost/test"}
	strongSecret := strings.Repeat("x", minProdSecretBytes)

	cases := []struct {
		name    string
		env     map[string]string
		wantErr string
	}{
		{"sem DATABASE_URL", map[string]string{}, "DATABASE_URL"},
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
			if c.name != "sem DATABASE_URL" {
				for k, v := range base {
					env[k] = v
				}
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
