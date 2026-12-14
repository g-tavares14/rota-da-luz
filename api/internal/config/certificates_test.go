package config

import (
	"strings"
	"testing"
)

func TestCertificateLab(t *testing.T) {
	env := devEnv()
	cfg, err := LoadFrom(lookupFrom(env))
	if err != nil || cfg.Certificates != nil {
		t.Fatal("ligado por padrão", err)
	}
	env["CERTIFICATES_DEV"] = "true"
	env["CERTIFICATE_FONT_DIR"] = "../../../app/assets/fontes"
	env["CERTIFICATE_ISSUER"] = "Laboratório"
	env["CERTIFICATE_BASE_URL"] = "https://exemplo.invalid"
	cfg, err = LoadFrom(lookupFrom(env))
	if err != nil || cfg.Certificates == nil || cfg.Certificates.Issuer != "Laboratório" {
		t.Fatal(err)
	}
	for key, value := range map[string]string{
		"APP_ENV": "production", "CERTIFICATES_DEV": "yes", "CERTIFICATE_ISSUER": "", "CERTIFICATE_BASE_URL": "http://example.invalid", "CERTIFICATE_FONT_DIR": t.TempDir(), "DATABASE_URL": "postgres://user:senha-privada@exemplo.invalid/banco",
	} {
		prev := env[key]
		env[key] = value
		_, err = LoadFrom(lookupFrom(env))
		if err == nil || strings.Contains(err.Error(), "senha-privada") {
			t.Fatal(key, "não recusou ou revelou informação privada")
		}
		env[key] = prev
	}
}
