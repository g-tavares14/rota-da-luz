package config

import "testing"

func TestLoadFromUsesDefaults(t *testing.T) {
	env := map[string]string{"DATABASE_URL": "postgres://localhost/test"}

	cfg, err := LoadFrom(func(key string) string { return env[key] })
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}
	if cfg.Env != "development" {
		t.Errorf("Env = %q, esperado %q", cfg.Env, "development")
	}
	if cfg.Port != "8080" {
		t.Errorf("Port = %q, esperado %q", cfg.Port, "8080")
	}
	if cfg.DatabaseURL != env["DATABASE_URL"] {
		t.Errorf("DatabaseURL = %q, esperado %q", cfg.DatabaseURL, env["DATABASE_URL"])
	}
}

func TestLoadFromReadsAllVariables(t *testing.T) {
	env := map[string]string{
		"APP_ENV":      "production",
		"PORT":         "9090",
		"DATABASE_URL": "postgres://db/rotadaluz",
	}

	cfg, err := LoadFrom(func(key string) string { return env[key] })
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}
	want := Config{Env: "production", Port: "9090", DatabaseURL: "postgres://db/rotadaluz"}
	if cfg != want {
		t.Errorf("cfg = %+v, esperado %+v", cfg, want)
	}
}

func TestLoadFromRequiresDatabaseURL(t *testing.T) {
	_, err := LoadFrom(func(string) string { return "" })
	if err == nil {
		t.Fatal("esperava erro sem DATABASE_URL")
	}
}
