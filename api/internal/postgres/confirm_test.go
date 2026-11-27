package postgres

import (
	"bytes"
	"context"
	"errors"
	"sync"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// sentVerification grava uma verificação já enviada para o destino.
func sentVerification(t *testing.T, repo *Verifications, channel verification.Channel, destination string) verification.Verification {
	t.Helper()
	v := newVerification(destination)
	v.Channel = channel
	created, err := repo.Create(context.Background(), v, 10*time.Minute, allow)
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if err := repo.MarkSent(context.Background(), created); err != nil {
		t.Fatalf("MarkSent: %v", err)
	}
	return created
}

// decideWith é o decide do serviço com o código certo ou errado.
func decideWith(right bool) func(verification.Verification, time.Time) (verification.Verification, error) {
	return func(v verification.Verification, now time.Time) (verification.Verification, error) {
		return verification.DefaultLimits.Decide(v, verification.PurposeAppLogin, now,
			func(verification.Verification) bool { return right })
	}
}

func newAppSession() session.NewApp {
	s, _ := session.NewAppSession(testIP, "teste", session.DefaultAppPolicy)
	return s
}

func countRows(t *testing.T, pool *pgxpool.Pool, query string, args ...any) int {
	t.Helper()
	var n int
	if err := pool.QueryRow(context.Background(), query, args...).Scan(&n); err != nil {
		t.Fatalf("contar: %v", err)
	}
	return n
}

func TestConfirmAppLogin(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()
	v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")

	// Código errado: a tentativa fica gravada e nada mais é criado.
	_, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(false), newAppSession())
	var wrong *verification.WrongCodeError
	if !errors.As(err, &wrong) || wrong.Remaining != 4 {
		t.Fatalf("erro = %v, esperado código errado com 4 restantes", err)
	}
	if n := countRows(t, pool, `SELECT attempts FROM verifications WHERE id = $1::uuid`, v.ID.String()); n != 1 {
		t.Errorf("tentativas = %d, esperado 1", n)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM accounts`); n != 0 {
		t.Errorf("criou %d contas com o código errado", n)
	}

	// Código certo: confirma, cria a conta e a sessão.
	s := newAppSession()
	account, expiry, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), s)
	if err != nil {
		t.Fatalf("ConfirmAppLogin: %v", err)
	}
	if account.ID == (uuid.UUID{}) || account.ProfileComplete {
		t.Errorf("conta = %+v, esperado nova e sem cadastro", account)
	}
	if got := statusOf(t, pool, v.ID); got != verification.StatusConfirmed {
		t.Errorf("estado = %s, esperado confirmed", got)
	}

	var accessHash, refreshHash []byte
	var createdAt, expiresAt time.Time
	var phone string
	err = pool.QueryRow(ctx, `
		SELECT s.token_hash, s.refresh_hash, s.created_at, s.expires_at, a.phone
		FROM sessions s JOIN accounts a ON a.id = s.account_id
		WHERE s.id = $1::uuid AND s.audience = 'app' AND s.revoked_at IS NULL`,
		s.ID.String(),
	).Scan(&accessHash, &refreshHash, &createdAt, &expiresAt, &phone)
	if err != nil {
		t.Fatalf("ler sessão: %v", err)
	}
	if !bytes.Equal(accessHash, s.AccessHash) || !bytes.Equal(refreshHash, s.RefreshHash) {
		t.Error("a sessão não guardou os hashes dos tokens")
	}
	if phone != "+5512991234567" {
		t.Errorf("celular da conta = %q", phone)
	}
	for _, tc := range []struct {
		name      string
		got, want time.Duration
	}{
		{"acesso", expiry.AccessExpiresAt.Sub(createdAt), session.DefaultAppPolicy.AccessTTL},
		{"renovação", expiry.RefreshExpiresAt.Sub(createdAt), session.DefaultAppPolicy.RefreshIdle},
		{"prazo máximo", expiresAt.Sub(createdAt), session.DefaultAppPolicy.MaxAge},
	} {
		if tc.got != tc.want {
			t.Errorf("prazo de %s = %v, esperado %v", tc.name, tc.got, tc.want)
		}
	}

	// O mesmo código de novo: já usado.
	if _, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), newAppSession()); !errors.Is(err, verification.ErrCodeUsed) {
		t.Errorf("erro = %v, esperado ErrCodeUsed", err)
	}

	// Outro código para o mesmo celular entra na mesma conta.
	v2 := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")
	again, _, err := repo.ConfirmAppLogin(ctx, v2.ID, decideWith(true), newAppSession())
	if err != nil {
		t.Fatalf("ConfirmAppLogin: %v", err)
	}
	if again.ID != account.ID {
		t.Errorf("conta = %s, esperado a mesma %s", again.ID, account.ID)
	}

	// Pelo e-mail é outra conta (seção 2 da sessão).
	v3 := sentVerification(t, repo, verification.ChannelEmail, "ana@email.com")
	byEmail, _, err := repo.ConfirmAppLogin(ctx, v3.ID, decideWith(true), newAppSession())
	if err != nil {
		t.Fatalf("ConfirmAppLogin: %v", err)
	}
	if byEmail.ID == account.ID {
		t.Error("o e-mail caiu na conta do celular")
	}
}

func TestConfirmAppLoginNotFound(t *testing.T) {
	repo := NewVerifications(testPool(t))
	_, _, err := repo.ConfirmAppLogin(context.Background(), uuid.NewV4(), decideWith(true), newAppSession())
	if !errors.Is(err, verification.ErrVerificationNotFound) {
		t.Errorf("erro = %v, esperado ErrVerificationNotFound", err)
	}
}

// A 6ª sessão da conta derruba a usada há mais tempo.
func TestConfirmAppLoginSessionLimit(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()
	limit := session.DefaultAppPolicy.MaxPerAccount

	var first session.NewApp
	for i := range limit + 1 {
		v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")
		s := newAppSession()
		if i == 0 {
			first = s
		}
		if _, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), s); err != nil {
			t.Fatalf("ConfirmAppLogin %d: %v", i+1, err)
		}
	}

	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE revoked_at IS NULL`); n != limit {
		t.Errorf("%d sessões ativas, esperado %d", n, limit)
	}
	var reason string
	if err := pool.QueryRow(ctx, `SELECT revoked_reason FROM sessions WHERE id = $1::uuid`, first.ID.String()).Scan(&reason); err != nil {
		t.Fatalf("ler a primeira sessão: %v", err)
	}
	if reason != string(session.RevokedTooManySessions) {
		t.Errorf("motivo = %q, esperado too_many_sessions", reason)
	}
}

// Dez confirmações ao mesmo tempo com o código certo: o FOR UPDATE deixa só
// uma abrir sessão; as outras encontram o código já usado.
func TestConfirmAppLoginConcurrent(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")

	var wg sync.WaitGroup
	results := make(chan error, 10)
	for range 10 {
		wg.Go(func() {
			_, _, err := repo.ConfirmAppLogin(context.Background(), v.ID, decideWith(true), newAppSession())
			results <- err
		})
	}
	wg.Wait()
	close(results)

	ok, used := 0, 0
	for err := range results {
		switch {
		case err == nil:
			ok++
		case errors.Is(err, verification.ErrCodeUsed):
			used++
		default:
			t.Errorf("erro inesperado: %v", err)
		}
	}
	if ok != 1 || used != 9 {
		t.Errorf("%d confirmaram e %d acharam o código usado, esperado 1 e 9", ok, used)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions`); n != 1 {
		t.Errorf("%d sessões criadas, esperado 1", n)
	}
}
