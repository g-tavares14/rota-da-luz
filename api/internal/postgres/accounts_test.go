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
