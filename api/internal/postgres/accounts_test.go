package postgres

import (
	"context"
	"errors"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// setLastSeen muda o último uso da conta para ago atrás (um interval do
// PostgreSQL).
func setLastSeen(t *testing.T, pool *pgxpool.Pool, id uuid.UUID, ago string) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `
		UPDATE accounts SET last_seen_at = now() - $2::text::interval WHERE id = $1::uuid`,
		id.String(), ago); err != nil {
		t.Fatalf("mudar o último uso: %v", err)
	}
}

// seenNow diz se a conta foi usada no último minuto.
func seenNow(t *testing.T, pool *pgxpool.Pool, id uuid.UUID) bool {
	t.Helper()
	return countRows(t, pool, `
		SELECT count(*) FROM accounts
		WHERE id = $1::uuid AND last_seen_at > now() - interval '1 minute'`, id.String()) == 1
}

func TestConfirmMarksAccountSeen(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	for _, tc := range []struct {
		channel     verification.Channel
		destination string
	}{
		{verification.ChannelSMS, "+5512991234567"},
		{verification.ChannelEmail, "ana@example.com"},
	} {
		t.Run(string(tc.channel), func(t *testing.T) {
			v := sentVerification(t, repo, tc.channel, tc.destination)
			first, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), newAppSession())
			if err != nil {
				t.Fatalf("ConfirmAppLogin: %v", err)
			}
			if !seenNow(t, pool, first.ID) {
				t.Error("a conta nova não ficou com o uso de agora")
			}

			setLastSeen(t, pool, first.ID, "1 year")
			v = sentVerification(t, repo, tc.channel, tc.destination)
			// Um código errado não é uso da conta.
			if _, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(false), newAppSession()); err == nil {
				t.Fatal("o código errado abriu uma sessão")
			}
			if seenNow(t, pool, first.ID) {
				t.Error("o código errado contou como uso da conta")
			}
			second, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), newAppSession())
			if err != nil {
				t.Fatalf("ConfirmAppLogin de novo: %v", err)
			}
			if second.ID != first.ID || !seenNow(t, pool, first.ID) {
				t.Error("entrar de novo não gravou o uso da conta")
			}
		})
	}
}

func TestRefreshMarksAccountSeen(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	account := openAccount(t, pool, "+5512991234567")
	_, first := openAppSession(t, pool, "+5512991234567")

	// A troca normal e a repetida, com a resposta da primeira perdida.
	for _, name := range []string{"troca", "repetida"} {
		setLastSeen(t, pool, account, "1 year")
		if _, _, err := refresh(sessions, first.Refresh); err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if !seenNow(t, pool, account) {
			t.Errorf("%s: a renovação não gravou o uso da conta", name)
		}
	}

	// Uma renovação recusada não é uso da conta.
	s, revoked := openAppSession(t, pool, "+5512991234567")
	setLastSeen(t, pool, account, "1 year")
	if err := sessions.RevokeApp(context.Background(), s.ID, session.RevokedLogout); err != nil {
		t.Fatalf("RevokeApp: %v", err)
	}
	if _, _, err := refresh(sessions, revoked.Refresh); !errors.Is(err, session.ErrSessionRevoked) {
		t.Fatalf("erro = %v, esperado ErrSessionRevoked", err)
	}
	if seenNow(t, pool, account) {
		t.Error("a renovação recusada contou como uso da conta")
	}
}

func TestRefreshDoesNotWaitForAccount(t *testing.T) {
	// A confirmação trava a conta e depois as sessões dela. Se a renovação,
	// que já travou a sessão, esperasse pela conta, as duas travariam.
	pool := testPool(t)
	sessions := NewSessions(pool)
	account := openAccount(t, pool, "+5512991234567")
	_, tokens := openAppSession(t, pool, "+5512991234567")

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	tx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("Begin: %v", err)
	}
	defer tx.Rollback(context.Background())
	if _, err := tx.Exec(ctx, `UPDATE accounts SET last_seen_at = now() WHERE id = $1::uuid`, account.String()); err != nil {
		t.Fatalf("travar a conta: %v", err)
	}

	next, _ := newRotation()
	if _, _, err := sessions.RefreshApp(ctx, session.Hash(tokens.Refresh), session.DefaultAppPolicy.DecideRefresh, next); err != nil {
		t.Errorf("a renovação esperou pela conta: %v", err)
	}
}

func TestAccountsDeleteOld(t *testing.T) {
	pool := testPool(t)
	profiles := NewProfiles(pool)
	ctx := context.Background()

	unused := openAccount(t, pool, "+5512991234567")
	almost := openAccount(t, pool, "+5512991234568")
	active := openAccount(t, pool, "+5512991234569")
	for _, account := range []uuid.UUID{unused, almost, active} {
		if _, err := profiles.Save(ctx, account, storedProfile(t, account)); err != nil {
			t.Fatalf("Save: %v", err)
		}
	}
	setLastSeen(t, pool, unused, "2 years 1 minute")
	setLastSeen(t, pool, almost, "1 year 11 months")

	deleted, err := NewAccounts(pool).DeleteOld(ctx)
	if err != nil {
		t.Fatalf("DeleteOld: %v", err)
	}
	if deleted != 1 {
		t.Errorf("apagou %d contas, esperado 1", deleted)
	}

	// Da conta parada não sobra nada; as outras ficam inteiras.
	for _, tc := range []struct {
		name    string
		account uuid.UUID
		want    int
	}{
		{"sem uso há 2 anos", unused, 0},
		{"sem uso há 1 ano e 11 meses", almost, 1},
		{"em uso", active, 1},
	} {
		for _, query := range []string{
			`SELECT count(*) FROM accounts WHERE id = $1::uuid`,
			`SELECT count(*) FROM profiles WHERE account_id = $1::uuid`,
			`SELECT count(*) FROM sessions WHERE account_id = $1::uuid`,
		} {
			if n := countRows(t, pool, query, tc.account.String()); n != tc.want {
				t.Errorf("%s: %s = %d, esperado %d", tc.name, query, n, tc.want)
			}
		}
	}
}

func TestAccountsDeleteOldKeepsReturningAccount(t *testing.T) {
	// A pessoa volta depois de 2 anos, bem na hora da limpeza: a limpeza
	// espera e vê que a conta voltou a ser usada.
	pool := testPool(t)
	account := openAccount(t, pool, "+5512991234567")
	setLastSeen(t, pool, account, "3 years")

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	tx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatalf("Begin: %v", err)
	}
	defer tx.Rollback(context.Background())
	if _, err := tx.Exec(ctx, touchAccountByPhone, "+5512991234567", time.Now()); err != nil {
		t.Fatalf("marcar o uso: %v", err)
	}

	type result struct {
		deleted int64
		err     error
	}
	done := make(chan result, 1)
	go func() {
		deleted, err := NewAccounts(pool).DeleteOld(ctx)
		done <- result{deleted, err}
	}()
	// Espera a limpeza parar na trava da conta.
	for countRows(t, pool, `
		SELECT count(*) FROM pg_stat_activity
		WHERE wait_event_type = 'Lock' AND query LIKE '%DELETE FROM accounts%' AND pid <> pg_backend_pid()`) == 0 {
		if ctx.Err() != nil {
			t.Fatal("a limpeza não esperou pela conta travada")
		}
		time.Sleep(10 * time.Millisecond)
	}
	if err := tx.Commit(ctx); err != nil {
		t.Fatalf("Commit: %v", err)
	}

	if got := <-done; got.err != nil || got.deleted != 0 {
		t.Errorf("DeleteOld = %d, %v; esperado nenhuma conta apagada", got.deleted, got.err)
	}
	if !seenNow(t, pool, account) {
		t.Error("a conta que voltou a ser usada foi apagada")
	}
}
