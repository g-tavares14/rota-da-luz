package postgres

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/netip"
	"os"
	"strings"
	"sync"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
	"github.com/g-tavares14/rota-da-luz/api/migrations"
)

// testPool conecta no banco de TEST_DATABASE_URL num schema próprio,
// apagado no fim, e aplica as migrações nele. Sem a variável, o teste é
// pulado: o CI e o "go test ./..." comum não precisam de banco.
//
//	TEST_DATABASE_URL=$DATABASE_URL go test ./internal/postgres/
func testPool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	url := os.Getenv("TEST_DATABASE_URL")
	if url == "" {
		t.Skip("TEST_DATABASE_URL não definida")
	}
	ctx := context.Background()

	schema := "test_" + strings.ToLower(strings.ReplaceAll(uuid.NewV4().String(), "-", ""))
	admin, err := pgx.Connect(ctx, url)
	if err != nil {
		t.Fatalf("conectar: %v", err)
	}
	defer admin.Close(ctx)
	if _, err := admin.Exec(ctx, "CREATE SCHEMA "+schema); err != nil {
		t.Fatalf("criar schema: %v", err)
	}
	t.Cleanup(func() {
		conn, err := pgx.Connect(context.Background(), url)
		if err != nil {
			t.Errorf("conectar para limpar: %v", err)
			return
		}
		defer conn.Close(context.Background())
		if _, err := conn.Exec(context.Background(), "DROP SCHEMA "+schema+" CASCADE"); err != nil {
			t.Errorf("apagar schema: %v", err)
		}
	})

	cfg, err := pgxpool.ParseConfig(url)
	if err != nil {
		t.Fatalf("config: %v", err)
	}
	// O public fica depois do schema do teste: é onde estão os tipos e as
	// funções do PostGIS (geography, ST_*). As tabelas e o controle do goose
	// são criados no primeiro schema da lista, o do teste.
	cfg.ConnConfig.RuntimeParams["search_path"] = schema + ",public"
	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		t.Fatalf("pool: %v", err)
	}
	t.Cleanup(pool.Close)

	if err := Migrate(ctx, pool, migrations.FS, slog.New(slog.NewTextHandler(io.Discard, nil))); err != nil {
		t.Fatalf("migrar: %v", err)
	}
	return pool
}

var testIP = netip.MustParseAddr("203.0.113.7")

func newVerification(destination string) verification.Verification {
	return verification.Verification{
		ID:          uuid.NewV4(),
		Channel:     verification.ChannelSMS,
		Destination: destination,
		Purpose:     verification.PurposeAppLogin,
		CodeHash:    make([]byte, 32),
		IP:          testIP,
	}
}

func allow(verification.History) error { return nil }

func statusOf(t *testing.T, pool *pgxpool.Pool, id uuid.UUID) verification.Status {
	t.Helper()
	var s verification.Status
	if err := pool.QueryRow(context.Background(), `SELECT status FROM verifications WHERE id = $1::uuid`, id.String()).Scan(&s); err != nil {
		t.Fatalf("ler estado: %v", err)
	}
	return s
}

func TestVerificationsLifecycle(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	// Primeiro pedido: histórico vazio.
	first := newVerification("+5512991234567")
	var seen verification.History
	created, err := repo.Create(ctx, first, 10*time.Minute, func(h verification.History) error {
		seen = h
		return nil
	})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if len(seen.DestinationRequests) != 0 || len(seen.IPRequests) != 0 || !seen.LastSentAt.IsZero() {
		t.Errorf("histórico do primeiro pedido = %+v, esperado vazio", seen)
	}
	if got := created.ExpiresAt.Sub(created.CreatedAt); got != 10*time.Minute {
		t.Errorf("validade = %v, esperado 10m", got)
	}
	if err := repo.MarkSent(ctx, created); err != nil {
		t.Fatalf("MarkSent: %v", err)
	}

	// Um pedido que falhou entra no limite, mas não na espera de reenvio.
	failed := newVerification("+5512991234567")
	if _, err := repo.Create(ctx, failed, 10*time.Minute, allow); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if err := repo.MarkFailed(ctx, failed.ID); err != nil {
		t.Fatalf("MarkFailed: %v", err)
	}

	// Reenvio: o histórico vê os dois pedidos e o novo substitui o primeiro.
	second := newVerification("+5512991234567")
	created2, err := repo.Create(ctx, second, 10*time.Minute, func(h verification.History) error {
		seen = h
		return nil
	})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if len(seen.DestinationRequests) != 2 || len(seen.IPRequests) != 2 {
		t.Errorf("histórico = %d do destino e %d do IP, esperado 2 e 2", len(seen.DestinationRequests), len(seen.IPRequests))
	}
	if !seen.LastSentAt.Equal(created.CreatedAt) {
		t.Errorf("LastSentAt = %v, esperado o do primeiro pedido %v", seen.LastSentAt, created.CreatedAt)
	}
	if err := repo.MarkSent(ctx, created2); err != nil {
		t.Fatalf("MarkSent: %v", err)
	}

	for id, want := range map[uuid.UUID]verification.Status{
		first.ID:  verification.StatusReplaced,
		failed.ID: verification.StatusFailed,
		second.ID: verification.StatusSent,
	} {
		if got := statusOf(t, pool, id); got != want {
			t.Errorf("estado de %s = %s, esperado %s", id, got, want)
		}
	}

	// Marcar de novo não vale: só sai de "sending" uma vez.
	if err := repo.MarkFailed(ctx, second.ID); err == nil {
		t.Error("MarkFailed numa verificação já enviada deveria falhar")
	}
}

func TestVerificationsCheckBlocksInsert(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	limit := &verification.TooManyCodesError{Wait: time.Minute}

	_, err := repo.Create(context.Background(), newVerification("ana@email.com"), 10*time.Minute,
		func(verification.History) error { return limit })

	if !errors.Is(err, limit) {
		t.Fatalf("erro = %v, esperado o erro do check", err)
	}
	var n int
	if err := pool.QueryRow(context.Background(), `SELECT count(*) FROM verifications`).Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != 0 {
		t.Errorf("gravou %d verificações, esperado 0", n)
	}
}

// Dez pedidos ao mesmo tempo para o mesmo destino, com limite de 5: a trava
// da transação tem que deixar passar só 5.
func TestVerificationsConcurrentRequestsRespectLimit(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	limits := verification.DefaultLimits
	limits.ResendWait = 0

	var wg sync.WaitGroup
	results := make(chan error, 10)
	for range 10 {
		wg.Go(func() {
			_, err := repo.Create(context.Background(), newVerification("+5511987654321"), 10*time.Minute, limits.Check)
			results <- err
		})
	}
	wg.Wait()
	close(results)

	ok, blocked := 0, 0
	for err := range results {
		var tooMany *verification.TooManyCodesError
		switch {
		case err == nil:
			ok++
		case errors.As(err, &tooMany):
			blocked++
		default:
			t.Errorf("erro inesperado: %v", err)
		}
	}
	if ok != limits.PerDestinationHour || blocked != 10-limits.PerDestinationHour {
		t.Errorf("%d passaram e %d foram barrados, esperado %d e %d", ok, blocked, limits.PerDestinationHour, 10-limits.PerDestinationHour)
	}
}

func TestVerificationsEmailAliasesShareLimit(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	first := newVerification("ana+1@email.com")
	first.Channel = verification.ChannelEmail
	if _, err := repo.Create(ctx, first, 10*time.Minute, allow); err != nil {
		t.Fatalf("Create: %v", err)
	}

	// Outro sufixo cai na mesma caixa: o histórico vê o pedido anterior.
	second := newVerification("ana+2@email.com")
	second.Channel = verification.ChannelEmail
	var seen verification.History
	if _, err := repo.Create(ctx, second, 10*time.Minute, func(h verification.History) error {
		seen = h
		return nil
	}); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if len(seen.DestinationRequests) != 1 {
		t.Errorf("pedidos do destino = %d, esperado 1 (o de ana+1)", len(seen.DestinationRequests))
	}

	// O código vai para o endereço digitado, com o sufixo.
	var destination, limitKey string
	if err := pool.QueryRow(ctx, `SELECT destination, limit_key FROM verifications WHERE id = $1::uuid`,
		second.ID.String()).Scan(&destination, &limitKey); err != nil {
		t.Fatalf("ler verificação: %v", err)
	}
	if destination != "ana+2@email.com" || limitKey != "ana@email.com" {
		t.Errorf("destination = %q, limit_key = %q", destination, limitKey)
	}
}

func TestVerificationsDeleteOld(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	old := newVerification("+5512991234567")
	recent := newVerification("+5512991234567")
	for _, v := range []verification.Verification{old, recent} {
		if _, err := repo.Create(ctx, v, 10*time.Minute, allow); err != nil {
			t.Fatalf("Create: %v", err)
		}
	}
	if _, err := pool.Exec(ctx, `UPDATE verifications SET created_at = now() - interval '25 hours' WHERE id = $1::uuid`, old.ID.String()); err != nil {
		t.Fatal(err)
	}

	deleted, err := repo.DeleteOld(ctx)
	if err != nil {
		t.Fatalf("DeleteOld: %v", err)
	}
	if deleted != 1 {
		t.Errorf("apagou %d, esperado 1", deleted)
	}
	if got := statusOf(t, pool, recent.ID); got != verification.StatusSending {
		t.Errorf("a recente sumiu ou mudou: %s", got)
	}
}

// createAt grava uma verificação no canal e estado pedidos, com created_at
// recuado em ago.
func createAt(t *testing.T, pool *pgxpool.Pool, repo *Verifications, channel verification.Channel, destination string, status verification.Status, ago time.Duration) {
	t.Helper()
	ctx := context.Background()
	v := newVerification(destination)
	v.Channel = channel
	if _, err := repo.Create(ctx, v, 10*time.Minute, allow); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if _, err := pool.Exec(ctx,
		`UPDATE verifications SET status = $2, created_at = now() - make_interval(secs => $3) WHERE id = $1::uuid`,
		v.ID.String(), status, ago.Seconds()); err != nil {
		t.Fatal(err)
	}
}

func TestVerificationsSMSUsage(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230001", verification.StatusSent, 10*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230002", verification.StatusFailed, 20*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230003", verification.StatusSent, 2*time.Hour)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230004", verification.StatusSent, 25*time.Hour)
	createAt(t, pool, repo, verification.ChannelEmail, "ana@email.com", verification.StatusSent, 5*time.Minute)

	// Os que falharam contam; os de mais de 24 horas e os e-mails, não.
	var seen verification.History
	sms := newVerification("+5512991230005")
	if _, err := repo.Create(ctx, sms, 10*time.Minute, func(h verification.History) error {
		seen = h
		return nil
	}); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if seen.SMSLastHour != 2 || seen.SMSLastDay != 3 {
		t.Errorf("uso = %d na hora e %d no dia, esperado 2 e 3", seen.SMSLastHour, seen.SMSLastDay)
	}

	// No e-mail, o orçamento nem é lido.
	mail := newVerification("bia@email.com")
	mail.Channel = verification.ChannelEmail
	if _, err := repo.Create(ctx, mail, 10*time.Minute, func(h verification.History) error {
		seen = h
		return nil
	}); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if seen.SMSLastHour != 0 || seen.SMSLastDay != 0 {
		t.Errorf("uso no e-mail = %d e %d, esperado zero", seen.SMSLastHour, seen.SMSLastDay)
	}

	// Orçamento esgotado: o erro volta como está e nada é gravado.
	limits := verification.DefaultLimits
	limits.SMSPerHour = 3
	blocked := newVerification("+5512991230006")
	_, err := repo.Create(ctx, blocked, 10*time.Minute, limits.Check)
	if !errors.Is(err, verification.ErrSMSBudgetExhausted) || !errors.Is(err, verification.ErrSendFailed) {
		t.Fatalf("erro = %v, esperado o orçamento esgotado", err)
	}
	var n int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM verifications WHERE id = $1::uuid`, blocked.ID.String()).Scan(&n); err != nil {
		t.Fatal(err)
	}
	if n != 0 {
		t.Error("gravou o pedido barrado pelo orçamento")
	}
}

func TestVerificationsSMSConversion(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)

	// Dentro da janela (70 a 10 minutos atrás): três celulares, um deles
	// com dois pedidos, e um que confirmou.
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230001", verification.StatusReplaced, 40*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230001", verification.StatusConfirmed, 30*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230002", verification.StatusSent, 30*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230003", verification.StatusBlocked, 60*time.Minute)
	// Fora da conta: o provedor recusou, ainda vale, antigo demais e e-mail.
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230004", verification.StatusFailed, 30*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230005", verification.StatusSent, 5*time.Minute)
	createAt(t, pool, repo, verification.ChannelSMS, "+5512991230006", verification.StatusConfirmed, 2*time.Hour)
	createAt(t, pool, repo, verification.ChannelEmail, "ana@email.com", verification.StatusConfirmed, 30*time.Minute)

	got, err := repo.SMSConversion(context.Background())
	if err != nil {
		t.Fatalf("SMSConversion: %v", err)
	}
	if want := (verification.Conversion{Destinations: 3, Confirmed: 1}); got != want {
		t.Errorf("conversão = %+v, esperado %+v", got, want)
	}
}

func TestVerificationsHistoryByPurposeAndWrongCodes(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()
	const phone = "+5512991234567"

	// Um código do app com 2 erros e a certa, um bloqueado (5 erros) e um
	// do painel para o mesmo celular, com 5 erros.
	confirmed := newVerification(phone)
	blocked := newVerification(phone)
	panel := newVerification(phone)
	panel.Purpose = verification.PurposePanelLogin
	for _, c := range []struct {
		v        verification.Verification
		status   verification.Status
		attempts int
		ago      time.Duration
	}{
		{confirmed, verification.StatusConfirmed, 3, 2 * time.Hour},
		{blocked, verification.StatusBlocked, 5, time.Hour},
		{panel, verification.StatusBlocked, 5, 30 * time.Minute},
	} {
		if _, err := repo.Create(ctx, c.v, 10*time.Minute, allow); err != nil {
			t.Fatalf("Create: %v", err)
		}
		if _, err := pool.Exec(ctx,
			`UPDATE verifications SET status = $2, attempts = $3, created_at = now() - make_interval(secs => $4) WHERE id = $1::uuid`,
			c.v.ID.String(), c.status, c.attempts, c.ago.Seconds()); err != nil {
			t.Fatal(err)
		}
	}

	var seen verification.History
	if _, err := repo.Create(ctx, newVerification(phone), 10*time.Minute, func(h verification.History) error {
		seen = h
		return nil
	}); err != nil {
		t.Fatalf("Create: %v", err)
	}

	// O pedido do painel não entra no histórico do app.
	if len(seen.DestinationRequests) != 2 {
		t.Errorf("%d pedidos do destino, esperado 2 (só os do app)", len(seen.DestinationRequests))
	}
	if len(seen.WrongCodes) != 2 || seen.WrongCodes[0].Count != 5 || seen.WrongCodes[1].Count != 2 {
		t.Fatalf("erros = %+v, esperado 5 do bloqueado e 2 do confirmado", seen.WrongCodes)
	}
	if !seen.WrongCodes[0].RequestedAt.Equal(seen.DestinationRequests[0]) {
		t.Errorf("os erros não têm a hora do pedido: %+v", seen)
	}
}

func TestVerificationsHistoryIPv6Network(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	// Dois /64 da mesma /48 e um de outra /48.
	for i, ip := range []string{"2001:db8:1:2::", "2001:db8:1:3::", "2001:db8:2:2::"} {
		v := newVerification(fmt.Sprintf("+551299123000%d", i))
		v.IP = netip.MustParseAddr(ip)
		if _, err := repo.Create(ctx, v, 10*time.Minute, allow); err != nil {
			t.Fatalf("Create: %v", err)
		}
	}

	var seen verification.History
	check := func(h verification.History) error {
		seen = h
		return nil
	}
	v6 := newVerification("+5512991239999")
	v6.IP = netip.MustParseAddr("2001:db8:1:2::")
	if _, err := repo.Create(ctx, v6, 10*time.Minute, check); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if seen.IP != v6.IP || len(seen.IPRequests) != 1 || len(seen.NetworkRequests) != 2 {
		t.Errorf("IP %v com %d pedidos do /64 e %d da /48, esperado %v, 1 e 2",
			seen.IP, len(seen.IPRequests), len(seen.NetworkRequests), v6.IP)
	}

	// No IPv4 não há rede para contar.
	v4 := newVerification("+5512991238888")
	if _, err := repo.Create(ctx, v4, 10*time.Minute, check); err != nil {
		t.Fatalf("Create: %v", err)
	}
	if !seen.IP.Is4() || seen.NetworkRequests != nil {
		t.Errorf("IPv4: IP %v e rede %v, esperado o IPv4 e nenhuma rede", seen.IP, seen.NetworkRequests)
	}
}
