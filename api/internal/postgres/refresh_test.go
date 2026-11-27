package postgres

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// openAppSession abre uma sessão do app pela confirmação do código e devolve
// os tokens dela.
func openAppSession(t *testing.T, pool *pgxpool.Pool, destination string) (session.NewApp, session.Tokens) {
	t.Helper()
	repo := NewVerifications(pool)
	v := sentVerification(t, repo, verification.ChannelSMS, destination)
	s, tokens := session.NewAppSession(testIP, "teste", session.DefaultAppPolicy)
	if _, _, err := repo.ConfirmAppLogin(context.Background(), v.ID, decideWith(true), s); err != nil {
		t.Fatalf("ConfirmAppLogin: %v", err)
	}
	return s, tokens
}

// newRotation sorteia um par novo, como o serviço faz.
func newRotation() (session.Rotation, session.Tokens) {
	_, tokens := session.NewAppSession(testIP, "", session.DefaultAppPolicy)
	return session.Rotation{
		AccessHash:  session.Hash(tokens.Access),
		RefreshHash: session.Hash(tokens.Refresh),
		Policy:      session.DefaultAppPolicy,
	}, tokens
}

// refresh renova com a regra de verdade da especificação.
func refresh(sessions *Sessions, refreshToken string) (session.Tokens, session.Expiry, error) {
	next, tokens := newRotation()
	_, expiry, err := sessions.RefreshApp(context.Background(), session.Hash(refreshToken), session.DefaultAppPolicy.DecideRefresh, next)
	return tokens, expiry, err
}

func accessWorks(t *testing.T, sessions *Sessions, access string) bool {
	t.Helper()
	_, err := sessions.AppSessionByAccessHash(context.Background(), session.Hash(access))
	if err != nil && !errors.Is(err, session.ErrNotFound) {
		t.Fatalf("AppSessionByAccessHash: %v", err)
	}
	return err == nil
}

func TestRefreshAppRotates(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	s, first := openAppSession(t, pool, "+5512991234567")

	next, tokens := newRotation()
	account, expiry, err := sessions.RefreshApp(context.Background(), session.Hash(first.Refresh), session.DefaultAppPolicy.DecideRefresh, next)
	if err != nil {
		t.Fatalf("RefreshApp: %v", err)
	}
	if account.ID.String() == "" || account.ProfileComplete {
		t.Errorf("conta = %+v", account)
	}
	if d := time.Until(expiry.AccessExpiresAt); d < 59*time.Minute || d > 61*time.Minute {
		t.Errorf("acesso vence em %v, esperado 1 h", d)
	}
	if d := time.Until(expiry.RefreshExpiresAt); d < 89*24*time.Hour || d > 91*24*time.Hour {
		t.Errorf("renovação vence em %v, esperado 90 dias", d)
	}

	if accessWorks(t, sessions, first.Access) {
		t.Error("o token de acesso antigo ainda vale")
	}
	if !accessWorks(t, sessions, tokens.Access) {
		t.Error("o token de acesso novo não vale")
	}
	if n := countRows(t, pool, `
		SELECT count(*) FROM sessions
		WHERE id = $1::uuid AND previous_refresh_hash = $2 AND refresh_hash = $3 AND rotated_at IS NOT NULL`,
		s.ID.String(), s.RefreshHash, next.RefreshHash); n != 1 {
		t.Error("o token atual não virou o anterior")
	}

	// O par novo também renova.
	if _, _, err := refresh(sessions, tokens.Refresh); err != nil {
		t.Errorf("renovar com o par novo: %v", err)
	}
}

func TestRefreshAppPreviousWithinGrace(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	_, first := openAppSession(t, pool, "+5512991234567")

	// A resposta da primeira troca se perdeu: o app pede de novo com o
	// token antigo, logo em seguida.
	lost, _, err := refresh(sessions, first.Refresh)
	if err != nil {
		t.Fatalf("primeira troca: %v", err)
	}
	retried, _, err := refresh(sessions, first.Refresh)
	if err != nil {
		t.Fatalf("pedido repetido: %v", err)
	}

	if accessWorks(t, sessions, lost.Access) {
		t.Error("o par perdido continua valendo")
	}
	if !accessWorks(t, sessions, retried.Access) {
		t.Error("o par do pedido repetido não vale")
	}
	if _, _, err := refresh(sessions, lost.Refresh); !errors.Is(err, session.ErrInvalidRefreshToken) {
		t.Errorf("renovar com o par perdido: erro = %v, esperado ErrInvalidRefreshToken", err)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE revoked_at IS NULL`); n != 1 {
		t.Error("o pedido repetido derrubou a sessão")
	}
}

func TestRefreshAppPreviousAfterGrace(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	s, first := openAppSession(t, pool, "+5512991234567")

	current, _, err := refresh(sessions, first.Refresh)
	if err != nil {
		t.Fatalf("primeira troca: %v", err)
	}
	if _, err := pool.Exec(context.Background(),
		`UPDATE sessions SET rotated_at = now() - interval '2 minutes 1 second' WHERE id = $1::uuid`, s.ID.String()); err != nil {
		t.Fatal(err)
	}

	// Alguém usou uma cópia do token anterior: as duas pontas saem.
	if _, _, err := refresh(sessions, first.Refresh); !errors.Is(err, session.ErrSessionRevoked) {
		t.Fatalf("reuso: erro = %v, esperado ErrSessionRevoked", err)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE id = $1::uuid AND revoked_reason = 'refresh_reuse'`, s.ID.String()); n != 1 {
		t.Error("a sessão não foi revogada por refresh_reuse")
	}
	if accessWorks(t, sessions, current.Access) {
		t.Error("o token de acesso atual ainda vale depois do reuso")
	}
	if _, _, err := refresh(sessions, current.Refresh); !errors.Is(err, session.ErrSessionRevoked) {
		t.Errorf("renovar com o token atual: erro = %v, esperado ErrSessionRevoked", err)
	}
}

func TestRefreshAppUnknownToken(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	_, first := openAppSession(t, pool, "+5512991234567")

	// Duas trocas atrás: o banco só guarda o anterior.
	second, _, err := refresh(sessions, first.Refresh)
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := refresh(sessions, second.Refresh); err != nil {
		t.Fatal(err)
	}

	for name, token := range map[string]string{
		"duas trocas atrás": first.Refresh,
		"inventado":         "rdl_rt_inventado",
		"token de acesso":   first.Access,
	} {
		if _, _, err := refresh(sessions, token); !errors.Is(err, session.ErrInvalidRefreshToken) {
			t.Errorf("%s: erro = %v, esperado ErrInvalidRefreshToken", name, err)
		}
	}
}

func TestRefreshAppEndedSessions(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)

	cases := []struct {
		name, update string
		want         error
	}{
		{"revogada", `UPDATE sessions SET revoked_at = now(), revoked_reason = 'logout' WHERE id = $1::uuid`, session.ErrSessionRevoked},
		{"90 dias sem uso", `UPDATE sessions SET refresh_expires_at = now() - interval '1 second' WHERE id = $1::uuid`, session.ErrSessionExpired},
		{"prazo máximo", `UPDATE sessions SET expires_at = now() - interval '1 second' WHERE id = $1::uuid`, session.ErrSessionExpired},
	}
	for i, tc := range cases {
		s, tokens := openAppSession(t, pool, "+551299123456"+string(rune('0'+i)))
		if _, err := pool.Exec(context.Background(), tc.update, s.ID.String()); err != nil {
			t.Fatal(err)
		}
		if _, _, err := refresh(sessions, tokens.Refresh); !errors.Is(err, tc.want) {
			t.Errorf("%s: erro = %v, esperado %v", tc.name, err, tc.want)
		}
		if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE id = $1::uuid AND token_hash = $2`, s.ID.String(), s.AccessHash); n != 1 {
			t.Errorf("%s: a sessão foi trocada", tc.name)
		}
	}
}

func TestRefreshAppKeepsMaxAge(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	s, first := openAppSession(t, pool, "+5512991234567")

	// Faltam 10 dias para o prazo máximo: os 90 dias não passam dele.
	if _, err := pool.Exec(context.Background(),
		`UPDATE sessions SET expires_at = now() + interval '10 days' WHERE id = $1::uuid`, s.ID.String()); err != nil {
		t.Fatal(err)
	}
	_, expiry, err := refresh(sessions, first.Refresh)
	if err != nil {
		t.Fatal(err)
	}
	if d := time.Until(expiry.RefreshExpiresAt); d > 10*24*time.Hour {
		t.Errorf("renovação vence em %v, depois do prazo máximo", d)
	}
}

func TestRefreshAppConcurrent(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	_, first := openAppSession(t, pool, "+5512991234567")

	var wg sync.WaitGroup
	results := make(chan session.Tokens, 10)
	for range 10 {
		wg.Go(func() {
			tokens, _, err := refresh(sessions, first.Refresh)
			if err != nil {
				t.Errorf("renovação: %v", err)
				return
			}
			results <- tokens
		})
	}
	wg.Wait()
	close(results)

	// Todas respondem (as outras caem na folga), mas só um par fica valendo.
	valid := 0
	for tokens := range results {
		if accessWorks(t, sessions, tokens.Access) {
			valid++
		}
	}
	if valid != 1 {
		t.Errorf("%d pares valendo, esperado 1", valid)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE revoked_at IS NULL AND previous_refresh_hash = $1`, session.Hash(first.Refresh)); n != 1 {
		t.Error("a sessão não ficou com o primeiro token como anterior")
	}
}
