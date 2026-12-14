package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/binary"
	"errors"
	"log/slog"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"reflect"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/config"
	"github.com/g-tavares14/rota-da-luz/api/internal/email"
	"github.com/g-tavares14/rota-da-luz/api/internal/postgres"
	"github.com/g-tavares14/rota-da-luz/api/internal/routemap"
	"github.com/g-tavares14/rota-da-luz/api/internal/sms"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// tick é o intervalo das rotinas nos testes.
const tick = 5 * time.Millisecond

// logBuffer guarda o log de várias goroutines ao mesmo tempo.
type logBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *logBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *logBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

func newTestLog() (*slog.Logger, *logBuffer) {
	buf := &logBuffer{}
	return slog.New(slog.NewTextHandler(buf, nil)), buf
}

// eventually espera cond virar verdade, ou falha depois de 5 s.
func eventually(t *testing.T, what string, cond func() bool) {
	t.Helper()
	eventuallyWithin(t, 5*time.Second, what, cond)
}

func eventuallyWithin(t *testing.T, limit time.Duration, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(limit)
	for time.Now().Before(deadline) {
		if cond() {
			return
		}
		time.Sleep(tick)
	}
	t.Fatalf("esperei %s e nada: %s", limit, what)
}

// runUntilCanceled roda fn numa goroutine e devolve um canal fechado
// quando fn termina.
func runUntilCanceled(fn func()) <-chan struct{} {
	done := make(chan struct{})
	go func() {
		defer close(done)
		fn()
	}()
	return done
}

func waitDone(t *testing.T, done <-chan struct{}) {
	t.Helper()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("a rotina não parou depois do cancelamento")
	}
}

// testDB conecta no banco de TEST_DATABASE_URL, ou pula o teste.
func testDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	dbURL := os.Getenv("TEST_DATABASE_URL")
	if dbURL == "" {
		t.Skip("TEST_DATABASE_URL não definida")
	}
	pool, err := postgres.Connect(context.Background(), dbURL)
	if err != nil {
		t.Fatalf("conectar: %v", err)
	}
	t.Cleanup(pool.Close)
	return pool
}

// unreachableDB é um pool que nunca consegue conexão: o pgxpool só conecta
// quando alguém pede uma, e na porta 1 ninguém atende.
func unreachableDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool, err := pgxpool.New(context.Background(), "postgres://ninguem@127.0.0.1:1/nada?connect_timeout=1")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return pool
}

func TestNewSMSSender(t *testing.T) {
	log, _ := newTestLog()
	mailer, err := email.NewSMTP(email.SMTPConfig{Host: "localhost", Port: 1025, From: "a@rotadaluz.local"})
	if err != nil {
		t.Fatal(err)
	}

	for _, tc := range []struct {
		provider string
		want     verification.SMSSender
	}{{config.SMSMailpit, sms.Mailpit{}}, {config.SMSConsole, sms.Console{}}, {config.SMSZenvia, &sms.Zenvia{}}} {
		cfg := config.Config{SMSProvider: tc.provider, ZenviaToken: "teste", ZenviaFrom: "teste"}
		sender, err := newSMSSender(cfg, log, mailer)
		if err != nil || reflect.TypeOf(sender) != reflect.TypeOf(tc.want) {
			t.Errorf("SMS_PROVIDER=%s: %T, %v", tc.provider, sender, err)
		}
	}
	if sender, err := newSMSSender(config.Config{}, log, mailer); err == nil || sender != nil {
		t.Error("provedor desconhecido não pode cair no console")
	}
}

// fakeCleaner conta as chamadas e devolve sempre o mesmo resultado.
type fakeCleaner struct {
	deleted int64
	err     error
	calls   atomic.Int32
}

func (f *fakeCleaner) DeleteOld(context.Context) (int64, error) {
	f.calls.Add(1)
	return f.deleted, f.err
}

func TestCleanupLoopRunsEveryCleaner(t *testing.T) {
	db := testDB(t)
	log, buf := newTestLog()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	withRows := &fakeCleaner{deleted: 3}
	empty := &fakeCleaner{}
	failing := &fakeCleaner{err: errors.New("tabela trancada")}
	done := runUntilCanceled(func() {
		cleanupLoop(ctx, log, db, tick, map[string]cleaner{"com linhas": withRows, "vazia": empty, "falha": failing})
	})

	// Outro pacote de teste pode estar com a trava da limpeza: o laço tenta
	// de novo a cada tick até conseguir.
	eventually(t, "a limpeza rodar duas vezes em cada tabela", func() bool {
		return withRows.calls.Load() >= 2 && empty.calls.Load() >= 2 && failing.calls.Load() >= 2
	})
	cancel()
	waitDone(t, done)

	out := buf.String()
	if !strings.Contains(out, "dados antigos apagados") || !strings.Contains(out, "table=\"com linhas\"") || !strings.Contains(out, "count=3") {
		t.Errorf("faltou o registro do que foi apagado:\n%s", out)
	}
	if !strings.Contains(out, "falha na limpeza") || !strings.Contains(out, "tabela trancada") {
		t.Errorf("faltou o registro da falha:\n%s", out)
	}
	if strings.Contains(out, "table=vazia") {
		t.Errorf("tabela sem nada apagado não deveria ir para o log:\n%s", out)
	}
}

func TestCleanupLoopLogsLockFailure(t *testing.T) {
	log, buf := newTestLog()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	c := &fakeCleaner{}
	done := runUntilCanceled(func() {
		cleanupLoop(ctx, log, unreachableDB(t), tick, map[string]cleaner{"x": c})
	})
	eventually(t, "o erro da trava ir para o log", func() bool {
		return strings.Contains(buf.String(), "falha ao coordenar a limpeza")
	})
	cancel()
	waitDone(t, done)

	if c.calls.Load() != 0 {
		t.Error("sem a trava, a limpeza não deveria rodar")
	}
}

// fakeCounter devolve sempre a mesma conversão.
type fakeCounter struct {
	conversion verification.Conversion
	err        error
	calls      atomic.Int32
}

func (f *fakeCounter) SMSConversion(context.Context) (verification.Conversion, error) {
	f.calls.Add(1)
	return f.conversion, f.err
}

func TestWatchSMSConversion(t *testing.T) {
	db := testDB(t)
	cases := []struct {
		name    string
		counter *fakeCounter
		want    string
		notWant string
	}{
		{
			name:    "conversão baixa avisa",
			counter: &fakeCounter{conversion: verification.Conversion{Destinations: 100, Confirmed: 5}},
			want:    "pode ser SMS pumping",
		},
		{
			name:    "conversão normal fica quieta",
			counter: &fakeCounter{conversion: verification.Conversion{Destinations: 100, Confirmed: 80}},
			notWant: "pode ser SMS pumping",
		},
		{
			name:    "erro do banco vai para o log",
			counter: &fakeCounter{err: errors.New("banco fora")},
			want:    "falha ao conferir a conversão dos SMS",
		},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			log, buf := newTestLog()
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()

			done := runUntilCanceled(func() { watchSMSConversion(ctx, log, db, tick, c.counter) })
			eventually(t, "a checagem rodar duas vezes", func() bool { return c.counter.calls.Load() >= 2 })
			cancel()
			waitDone(t, done)

			out := buf.String()
			if c.want != "" && !strings.Contains(out, c.want) {
				t.Errorf("log sem %q:\n%s", c.want, out)
			}
			if c.notWant != "" && strings.Contains(out, c.notWant) {
				t.Errorf("log com %q:\n%s", c.notWant, out)
			}
		})
	}
}

func TestWatchSMSConversionWaitsFirstTick(t *testing.T) {
	log, _ := newTestLog()
	ctx, cancel := context.WithCancel(context.Background())
	counter := &fakeCounter{}
	done := runUntilCanceled(func() { watchSMSConversion(ctx, log, unreachableDB(t), time.Hour, counter) })
	cancel()
	waitDone(t, done)
	if counter.calls.Load() != 0 {
		t.Error("a checagem só deveria rodar depois do primeiro intervalo")
	}
}

func TestWatchSMSConversionLogsLockFailure(t *testing.T) {
	log, buf := newTestLog()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	counter := &fakeCounter{}
	done := runUntilCanceled(func() { watchSMSConversion(ctx, log, unreachableDB(t), tick, counter) })
	eventually(t, "o erro da trava ir para o log", func() bool {
		return strings.Contains(buf.String(), "falha ao coordenar a checagem de conversão dos SMS")
	})
	cancel()
	waitDone(t, done)
}

// setEnv troca o ambiente inteiro que o run lê.
func setEnv(t *testing.T, env map[string]string) {
	t.Helper()
	for _, name := range []string{
		"APP_ENV", "PORT", "DATABASE_URL", "SMS_PROVIDER", "SMTP_HOST", "SMTP_PORT",
		"SMTP_USERNAME", "SMTP_PASSWORD", "EMAIL_FROM", "CODE_SECRET", "CPF_KEY", "TRUSTED_PROXIES",
		"ROUTE_TILES_FILE", "ZENVIA_API_TOKEN", "ZENVIA_FROM",
		"CERTIFICATES_DEV", "CERTIFICATE_ISSUER", "CERTIFICATE_BASE_URL", "CERTIFICATE_FONT_DIR",
	} {
		t.Setenv(name, env[name])
	}
}

func TestRunStopsOnInvalidConfig(t *testing.T) {
	setEnv(t, map[string]string{})
	log, _ := newTestLog()
	if err := run(log); err == nil || !strings.Contains(err.Error(), "APP_ENV") {
		t.Errorf("run sem APP_ENV: err = %v", err)
	}
}

func TestRunStopsWhenDatabaseIsDown(t *testing.T) {
	setEnv(t, map[string]string{
		"APP_ENV":      "development",
		"DATABASE_URL": "postgres://ninguem@127.0.0.1:1/nada?connect_timeout=1",
	})
	log, buf := newTestLog()
	if err := run(log); err == nil || !strings.Contains(err.Error(), "banco não respondeu") {
		t.Errorf("run com o banco fora: err = %v", err)
	}
	// Em desenvolvimento, as chaves que faltam são avisadas no log.
	for _, want := range []string{"CODE_SECRET vazia", "CPF_KEY vazia"} {
		if !strings.Contains(buf.String(), want) {
			t.Errorf("log sem o aviso %q", want)
		}
	}
}

// testSchemaURL cria um schema só para o teste e devolve a URL do banco de
// teste apontando para ele, para o run migrar ali e não no public.
func testSchemaURL(t *testing.T) string {
	t.Helper()
	dbURL := os.Getenv("TEST_DATABASE_URL")
	if dbURL == "" {
		t.Skip("TEST_DATABASE_URL não definida")
	}
	ctx := context.Background()
	schema := "test_main_" + strings.ToLower(rand.Text())

	admin, err := pgx.Connect(ctx, dbURL)
	if err != nil {
		t.Fatalf("conectar: %v", err)
	}
	defer admin.Close(ctx)
	if _, err := admin.Exec(ctx, "CREATE SCHEMA "+schema); err != nil {
		t.Fatalf("criar schema: %v", err)
	}
	t.Cleanup(func() {
		conn, err := pgx.Connect(context.Background(), dbURL)
		if err != nil {
			t.Errorf("conectar para limpar: %v", err)
			return
		}
		defer conn.Close(context.Background())
		if _, err := conn.Exec(context.Background(), "DROP SCHEMA "+schema+" CASCADE"); err != nil {
			t.Errorf("apagar schema: %v", err)
		}
	})

	u, err := url.Parse(dbURL)
	if err != nil {
		t.Fatalf("TEST_DATABASE_URL: %v", err)
	}
	q := u.Query()
	// O public fica depois do schema do teste: é onde estão os tipos e as
	// funções do PostGIS (geography, ST_*).
	q.Set("search_path", schema+",public")
	u.RawQuery = q.Encode()
	return u.String()
}

// writeTestMap grava um PMTiles v3 mínimo (cabeçalho e metadados sem
// compressão) e devolve o caminho.
func writeTestMap(t *testing.T) string {
	t.Helper()
	meta := []byte(`{"attribution":"© colaboradores do OpenStreetMap"}`)
	header := make([]byte, 127)
	copy(header, "PMTiles")
	header[7] = 3
	binary.LittleEndian.PutUint64(header[24:], 127)
	binary.LittleEndian.PutUint64(header[32:], uint64(len(meta)))
	header[97] = 1 // metadados sem compressão
	header[99] = 1 // tiles MVT
	header[100], header[101] = 8, 15
	path := filepath.Join(t.TempDir(), "rota-da-luz.pmtiles")
	if err := os.WriteFile(path, append(header, meta...), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestOpenRouteMap(t *testing.T) {
	log, buf := newTestLog()
	m, err := openRouteMap(config.Config{Env: config.EnvDevelopment}, log)
	if m != nil || err != nil || buf.String() != "" {
		t.Errorf("sem mapa em desenvolvimento: %v, %v, log %q", m, err, buf.String())
	}

	log, buf = newTestLog()
	m, err = openRouteMap(config.Config{Env: config.EnvProduction}, log)
	if m != nil || err != nil || !strings.Contains(buf.String(), "ROUTE_TILES_FILE vazia") || !strings.Contains(buf.String(), "level=WARN") {
		t.Errorf("sem mapa em produção: %v, %v, log %q", m, err, buf.String())
	}

	log, buf = newTestLog()
	m, err = openRouteMap(config.Config{Env: config.EnvProduction, RouteTilesFile: writeTestMap(t)}, log)
	if err != nil || m == nil || m.MaxZoom != 15 || !strings.Contains(buf.String(), "mapa offline pronto") {
		t.Fatalf("com mapa: %v, %v, log %q", m, err, buf.String())
	}
	_ = m.Close()
}

func TestRunStopsOnInvalidMap(t *testing.T) {
	path := filepath.Join(t.TempDir(), "mapa.mbtiles")
	if err := os.WriteFile(path, []byte("SQLite format 3\x00"+strings.Repeat(" ", 200)), 0o600); err != nil {
		t.Fatal(err)
	}
	setEnv(t, map[string]string{
		"APP_ENV":          "development",
		"DATABASE_URL":     "postgres://ninguem@127.0.0.1:1/nada?connect_timeout=1",
		"ROUTE_TILES_FILE": path,
	})
	log, _ := newTestLog()
	// Recusa antes de tentar o banco, que nem existe aqui.
	if err := run(log); !errors.Is(err, routemap.ErrInvalid) {
		t.Errorf("run com um MBTiles no lugar do mapa: err = %v", err)
	}
}

// TestRunServesAndStopsOnSignal sobe a API inteira (config, banco,
// migrações, rotinas e HTTP), confere o /health e desliga com SIGINT, como
// o Ctrl+C no terminal.
func TestRunServesAndStopsOnSignal(t *testing.T) {
	dbURL := testSchemaURL(t)
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := ln.Addr().(*net.TCPAddr).Port
	_ = ln.Close()

	setEnv(t, map[string]string{
		"APP_ENV":          "development",
		"PORT":             strconv.Itoa(port),
		"DATABASE_URL":     dbURL,
		"SMS_PROVIDER":     "console",
		"ROUTE_TILES_FILE": writeTestMap(t),
	})
	log, buf := newTestLog()

	done := make(chan error, 1)
	go func() { done <- run(log) }()

	health := "http://127.0.0.1:" + strconv.Itoa(port) + "/health"
	// As migrações esperam a trava do goose, que os testes do pacote
	// postgres, rodando ao mesmo tempo, também usam: daí o prazo longo.
	eventuallyWithin(t, time.Minute, "o /health responder", func() bool {
		select {
		case err := <-done:
			t.Fatalf("run parou antes de subir: %v\n%s", err, buf.String())
		default:
		}
		resp, err := http.Get(health)
		if err != nil {
			return false
		}
		_ = resp.Body.Close()
		return resp.StatusCode == http.StatusOK
	})

	// O pacote offline está ligado: sem a rota no schema novo, 404.
	resp, err := http.Get("http://127.0.0.1:" + strconv.Itoa(port) + "/v1/route/package")
	if err != nil {
		t.Fatal(err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusNotFound {
		t.Errorf("GET /v1/route/package sem rota: status %d, quer 404", resp.StatusCode)
	}

	// O mapa de ROUTE_TILES_FILE está ligado.
	resp, err = http.Get("http://127.0.0.1:" + strconv.Itoa(port) + "/v1/route/map")
	if err != nil {
		t.Fatal(err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK || resp.Header.Get("Content-Type") != "application/vnd.pmtiles" {
		t.Errorf("GET /v1/route/map: status %d, Content-Type %q", resp.StatusCode, resp.Header.Get("Content-Type"))
	}

	if err := syscall.Kill(os.Getpid(), syscall.SIGINT); err != nil {
		t.Fatalf("mandar SIGINT: %v", err)
	}
	select {
	case err := <-done:
		if err != nil {
			t.Errorf("run devolveu %v, esperado nil num desligamento normal", err)
		}
	case <-time.After(15 * time.Second):
		t.Fatal("run não desligou depois do SIGINT")
	}

	out := buf.String()
	for _, want := range []string{"mapa offline pronto", "conectado ao banco", "migração aplicada", "enviadores prontos", "API desligada"} {
		if !strings.Contains(out, want) {
			t.Errorf("log sem %q:\n%s", want, out)
		}
	}
}

type fakeProvisional struct {
	summary postgres.ProvisionalSummary
	err     error
}

func (f fakeProvisional) Provisional(context.Context) (postgres.ProvisionalSummary, error) {
	return f.summary, f.err
}

func TestWarnProvisionalRoute(t *testing.T) {
	cases := []struct {
		name string
		fake fakeProvisional
		want string
	}{
		{"rota provisória", fakeProvisional{summary: postgres.ProvisionalSummary{Routes: 1, StampPoints: 9}},
			"rota provisória em produção: 9 pontos de carimbo sem coordenada oficial"},
		{"só pontos provisórios", fakeProvisional{summary: postgres.ProvisionalSummary{StampPoints: 2}},
			"2 pontos de carimbo sem coordenada oficial"},
		{"tudo oficial", fakeProvisional{}, ""},
		{"erro no banco", fakeProvisional{err: errors.New("caiu")}, "não deu para conferir"},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			log, buf := newTestLog()
			warnProvisionalRoute(context.Background(), c.fake, log)
			if c.want == "" {
				if buf.String() != "" {
					t.Errorf("log devia ficar vazio: %s", buf.String())
				}
				return
			}
			if !strings.Contains(buf.String(), c.want) || !strings.Contains(buf.String(), "level=WARN") {
				t.Errorf("log sem aviso %q: %s", c.want, buf.String())
			}
		})
	}
}
