package postgres

import (
	"context"
	"errors"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

func TestRevokeApp(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	ctx := context.Background()

	// Dois aparelhos da mesma conta: sair de um não derruba o outro.
	s, tokens := openAppSession(t, pool, "+5512991234567")
	other, otherTokens := openAppSession(t, pool, "+5512991234567")

	if err := sessions.RevokeApp(ctx, s.ID, session.RevokedLogout); err != nil {
		t.Fatalf("RevokeApp: %v", err)
	}
	if accessWorks(t, sessions, tokens.Access) {
		t.Error("o token de acesso continua valendo depois da saída")
	}
	if _, _, err := refresh(sessions, tokens.Refresh); !errors.Is(err, session.ErrSessionRevoked) {
		t.Errorf("renovação depois da saída: erro = %v, esperado ErrSessionRevoked", err)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE id = $1::uuid AND revoked_reason = 'logout' AND revoked_at IS NOT NULL`, s.ID.String()); n != 1 {
		t.Error("a sessão não ficou revogada com o motivo logout")
	}
	if !accessWorks(t, sessions, otherTokens.Access) {
		t.Errorf("a sessão %v do outro aparelho caiu junto", other.ID)
	}
}

func TestRevokeAppKeepsEarlierRevocation(t *testing.T) {
	pool := testPool(t)
	sessions := NewSessions(pool)
	ctx := context.Background()

	// O reuso do token derrubou a sessão antes; sair depois não apaga o
	// rastro dele.
	s, _ := openAppSession(t, pool, "+5512991234567")
	if _, err := pool.Exec(ctx, `
		UPDATE sessions SET revoked_at = now() - interval '1 hour', revoked_reason = 'refresh_reuse'
		WHERE id = $1::uuid`, s.ID.String()); err != nil {
		t.Fatal(err)
	}
	if err := sessions.RevokeApp(ctx, s.ID, session.RevokedLogout); err != nil {
		t.Fatalf("RevokeApp: %v", err)
	}
	if n := countRows(t, pool, `
		SELECT count(*) FROM sessions
		WHERE id = $1::uuid AND revoked_reason = 'refresh_reuse' AND revoked_at < now() - interval '59 minutes'`,
		s.ID.String()); n != 1 {
		t.Error("a saída trocou o motivo ou a hora da revogação anterior")
	}

	// Uma sessão que já foi apagada pela limpeza também não é erro.
	if err := sessions.RevokeApp(ctx, uuid.NewV4(), session.RevokedLogout); err != nil {
		t.Errorf("RevokeApp de sessão que não existe: %v", err)
	}
}
