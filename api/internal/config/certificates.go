package config

import (
	"errors"

	"github.com/g-tavares14/rota-da-luz/api/internal/certificate"
	"github.com/jackc/pgx/v5/pgconn"
)

// CertificateLab reúne os dados do ensaio. Não há valores oficiais implícitos.
type CertificateLab struct {
	Issuer, BaseURL, FontDir string
}

func (cfg *Config) readCertificates(get func(string) string) error {
	switch get("CERTIFICATES_DEV") {
	case "", "false":
		return nil
	case "true":
		if cfg.Env != EnvDevelopment {
			return errors.New("CERTIFICATES_DEV só pode ser ligado em desenvolvimento")
		}
	default:
		return errors.New("CERTIFICATES_DEV aceita somente true ou false")
	}
	db, err := pgconn.ParseConfig(cfg.DatabaseURL)
	if err != nil || !localDatabase(db) {
		return errors.New("certificados de teste exigem banco local")
	}
	lab := &CertificateLab{Issuer: get("CERTIFICATE_ISSUER"), BaseURL: get("CERTIFICATE_BASE_URL"), FontDir: get("CERTIFICATE_FONT_DIR")}
	if err := certificate.ValidateIssuer(lab.Issuer); err != nil {
		return err
	}
	if err := certificate.ValidateBaseURL(lab.BaseURL); err != nil {
		return err
	}
	if err := certificate.ValidateFontDir(lab.FontDir); err != nil {
		return err
	}
	cfg.Certificates = lab
	return nil
}
