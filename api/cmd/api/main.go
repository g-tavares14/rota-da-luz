// Comando api sobe a API da Rota da Luz.
//
// Lê a configuração do ambiente (veja .env.example), conecta no PostgreSQL,
// aplica as migrações e atende HTTP até receber Ctrl+C ou SIGTERM.
package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/config"
	"github.com/g-tavares14/rota-da-luz/api/internal/email"
	"github.com/g-tavares14/rota-da-luz/api/internal/emergency"
	"github.com/g-tavares14/rota-da-luz/api/internal/httpapi"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
	"github.com/g-tavares14/rota-da-luz/api/internal/route"
	"github.com/g-tavares14/rota-da-luz/api/internal/routemap"
	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/sms"
	"github.com/g-tavares14/rota-da-luz/api/internal/stamp"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

// cleanupInterval é de quanto em quanto tempo as verificações, as sessões e
// as contas velhas são apagadas. Com a retenção de 24 h das verificações,
// nenhuma fica mais de 25 h no banco.
const cleanupInterval = time.Hour

// conversionInterval é de quanto em quanto tempo a API confere a conversão
// dos SMS (decisão 0022).
const conversionInterval = time.Hour

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stdout, nil))

	if err := run(log); err != nil {
		log.Error("a API parou com erro", slog.Any("error", err))
		os.Exit(1)
	}
}

func run(log *slog.Logger) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	cfg, err := config.Load()
	if err != nil {
		return err
	}
	log = log.With(slog.String("env", cfg.Env))
	if cfg.RandomCodeSecret {
		log.Warn("CODE_SECRET vazia: usando uma chave sorteada agora; os códigos pedidos antes de reiniciar a API não valem mais")
	}

	if cfg.DevCPFKey {
		log.Warn("CPF_KEY vazia: usando a chave fixa de desenvolvimento para cifrar os CPFs")
	}
	cpfCipher, err := profile.NewCPFCipher(cfg.CPFKey)
	if err != nil {
		return err
	}

	// O mapa é conferido antes do banco: arquivo errado não deixa a API
	// subir (docs/mapa-offline/README.md, seção 4.1).
	tiles, err := openRouteMap(cfg, log)
	if err != nil {
		return err
	}
	var tilesInfo *route.PackageMap
	key, err := stamp.PublicKey(os.Getenv("STAMP_PUBLIC_KEY"))
	if err != nil {
		return err
	}
	routerOpts := []httpapi.Option{httpapi.WithTrustedProxies(cfg.TrustedProxies)}
	if tiles != nil {
		defer func() { _ = tiles.Close() }()
		tilesInfo = tiles.Info()
		routerOpts = append(routerOpts, httpapi.WithRouteMap(tiles))
	}

	db, err := postgres.Connect(ctx, cfg.DatabaseURL)
	if err != nil {
		return err
	}
	defer db.Close()
	stamps := postgres.Stamps{Pool: db}
	if lab := cfg.Certificates; lab != nil {
		stamps.Certificates = postgres.NewCertificates(db, lab.Issuer, lab.BaseURL, lab.FontDir)
		routerOpts = append(routerOpts, httpapi.WithCertificates(stamps.Certificates))
	}
	routerOpts = append(routerOpts, httpapi.WithStamps(stamps, key))
	log.Info("conectado ao banco")

	if err := postgres.Migrate(ctx, db, migrations.FS, log); err != nil {
		return err
	}
	routes := postgres.NewRoutes(db)
	// Números de emergência e primeiros socorros do pacote offline: conteúdo
	// embutido, conferido antes de a API atender (decisão 0009).
	emergencyContent, err := emergency.Load()
	if err != nil {
		return err
	}
	if cfg.Env == config.EnvProduction {
		warnProvisionalRoute(ctx, routes, log)
	}

	mailer, err := email.NewSMTP(email.SMTPConfig{
		Host:       cfg.SMTPHost,
		Port:       cfg.SMTPPort,
		Username:   cfg.SMTPUsername,
		Password:   cfg.SMTPPassword,
		From:       cfg.EmailFrom,
		RequireTLS: cfg.Env == config.EnvProduction,
	})
	if err != nil {
		return err
	}

	sender, err := newSMSSender(cfg, log, mailer)
	if err != nil {
		return err
	}
	repo := postgres.NewVerifications(db)
	codes := verification.NewService(
		repo,
		sender,
		mailer,
		verification.NewHasher([]byte(cfg.CodeSecret)),
		log,
	)
	log.Info("enviadores prontos", slog.String("sms", cfg.SMSProvider), slog.String("smtp", cfg.SMTPHost))

	panel := postgres.Panel{Pool: db}
	panelOpt, err := httpapi.WithPanel(panel, codes, verification.NewHasher([]byte(cfg.CodeSecret)), os.Getenv("PANEL_ORIGIN"), cfg.Env == config.EnvProduction, log)
	if err != nil {
		return err
	}
	routerOpts = append(routerOpts, panelOpt)
	incidents := postgres.Incidents{Pool: db}
	var simulator verification.SMSSender
	if cfg.Env == config.EnvDevelopment && cfg.SMSProvider == config.SMSMailpit {
		// A cópia do Mailpit não deve registrar o texto do SOS nem o telefone.
		simulator = sms.NewMailpit(slog.New(slog.DiscardHandler), mailer)
	}
	routerOpts = append(routerOpts, httpapi.WithSOS(incidents, simulator, log))
	sessions := postgres.NewSessions(db)
	go cleanupLoop(ctx, log, db, cleanupInterval, map[string]cleaner{
		"posições":     postgres.Walks{Pool: db},
		"verificações": repo,
		"acessos":      panel,
		"ocorrências":  incidents,
		"avisos":       postgres.Notices{Pool: db},
		"sessões":      sessions,
		"contas":       postgres.NewAccounts(db),
	})
	go watchSMSConversion(ctx, log, db, conversionInterval, repo)

	router := httpapi.NewRouter(
		db,
		codes,
		session.NewService(sessions, log),
		profile.NewService(postgres.NewProfiles(db), cpfCipher, log),
		route.NewPackages(routes, route.MainSlug, emergencyContent, tilesInfo, log),
		log,
		routerOpts...,
	)
	if cfg.Certificates != nil {
		return httpapi.Run(ctx, "127.0.0.1:"+cfg.Port, router, log)
	}
	return httpapi.Run(ctx, ":"+cfg.Port, router, log)
}

// newSMSSender usa a configuração já validada. Nunca recorrer ao log
// como alternativa para um provedor desconhecido.
func newSMSSender(cfg config.Config, log *slog.Logger, mailer *email.SMTP) (verification.SMSSender, error) {
	switch cfg.SMSProvider {
	case config.SMSMailpit:
		return sms.NewMailpit(log, mailer), nil
	case config.SMSConsole:
		return sms.NewConsole(log), nil
	case config.SMSZenvia:
		return sms.NewZenvia(cfg.ZenviaToken, cfg.ZenviaFrom, http.DefaultTransport), nil
	default:
		return nil, errors.New("SMS_PROVIDER sem enviador")
	}
}

// openRouteMap abre o mapa offline de ROUTE_TILES_FILE. Sem a variável,
// devolve nil (a API sobe sem mapa) e, em produção, avisa no log.
func openRouteMap(cfg config.Config, log *slog.Logger) (*routemap.Map, error) {
	if cfg.RouteTilesFile == "" {
		if cfg.Env == config.EnvProduction {
			log.Warn("ROUTE_TILES_FILE vazia: a API sobe sem o mapa offline e o app fica sem mapa para baixar")
		}
		return nil, nil
	}
	m, err := routemap.Open(cfg.RouteTilesFile)
	if err != nil {
		return nil, err
	}
	log.Info("mapa offline pronto",
		slog.String("path", m.Path),
		slog.Int64("bytes", m.Bytes),
		slog.String("sha256", m.SHA256),
		slog.Int("min_zoom", m.MinZoom),
		slog.Int("max_zoom", m.MaxZoom),
	)
	return m, nil
}

// cleaner apaga os dados velhos de uma tabela (LGPD).
type cleaner interface {
	DeleteOld(ctx context.Context) (int64, error)
}

// cleanupLoop roda a limpeza de cada tabela ao subir e depois a cada
// interval, até o ctx ser cancelado. Usa trava de sessão no PostgreSQL para
// que apenas uma instância execute a limpeza por vez. O interval vem de fora
// para os testes não esperarem uma hora.
func cleanupLoop(ctx context.Context, log *slog.Logger, db *pgxpool.Pool, interval time.Duration, cleaners map[string]cleaner) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()
	for {
		_, err := postgres.TryWithLock(ctx, db, postgres.LockCleanup, func(ctx context.Context) error {
			for name, c := range cleaners {
				deleted, err := c.DeleteOld(ctx)
				switch {
				case err != nil && ctx.Err() == nil:
					log.ErrorContext(ctx, "falha na limpeza", slog.String("table", name), slog.Any("error", err))
				case deleted > 0:
					log.InfoContext(ctx, "dados antigos apagados", slog.String("table", name), slog.Int64("count", deleted))
				}
			}
			return nil
		})
		if err != nil && ctx.Err() == nil {
			log.ErrorContext(ctx, "falha ao coordenar a limpeza", slog.Any("error", err))
		}

		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}
	}
}

// conversionCounter conta a conversão dos SMS. Implementação em
// internal/postgres.
type conversionCounter interface {
	SMSConversion(ctx context.Context) (verification.Conversion, error)
}

// watchSMSConversion escreve um aviso no log quando muitos SMS são enviados
// e poucos códigos confirmados, o sinal de SMS pumping (decisão 0022). Roda
// a cada interval numa única instância por vez, até o ctx ser cancelado.
func watchSMSConversion(ctx context.Context, log *slog.Logger, db *pgxpool.Pool, interval time.Duration, counter conversionCounter) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}

		_, err := postgres.TryWithLock(ctx, db, postgres.LockSMSConversion, func(ctx context.Context) error {
			conversion, err := counter.SMSConversion(ctx)
			switch {
			case err != nil && ctx.Err() == nil:
				log.ErrorContext(ctx, "falha ao conferir a conversão dos SMS", slog.Any("error", err))
			case err == nil && conversion.Low():
				log.WarnContext(ctx, "poucos códigos de SMS confirmados: pode ser SMS pumping",
					slog.Int("destinations", conversion.Destinations), slog.Int("confirmed", conversion.Confirmed))
			}
			return nil
		})
		if err != nil && ctx.Err() == nil {
			log.ErrorContext(ctx, "falha ao coordenar a checagem de conversão dos SMS", slog.Any("error", err))
		}
	}
}

// provisionalCounter conta o que ainda é provisório na rota.
type provisionalCounter interface {
	Provisional(ctx context.Context) (postgres.ProvisionalSummary, error)
}

// warnProvisionalRoute avisa no log, ao subir em produção, se a rota ou algum
// ponto de carimbo ainda é provisório (docs/rota/README.md, seção 5.3). Não
// impede a API de subir: o piloto pode precisar dela assim.
func warnProvisionalRoute(ctx context.Context, routes provisionalCounter, log *slog.Logger) {
	s, err := routes.Provisional(ctx)
	if err != nil {
		log.Warn("não deu para conferir se a rota é provisória", slog.Any("error", err))
		return
	}
	if s.Routes == 0 && s.StampPoints == 0 {
		return
	}
	log.Warn(fmt.Sprintf("rota provisória em produção: %d pontos de carimbo sem coordenada oficial", s.StampPoints),
		slog.Int("provisional_routes", s.Routes),
		slog.Int("provisional_stamp_points", s.StampPoints),
	)
}
