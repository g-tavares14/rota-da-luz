package postgres

import (
	"context"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

func TestSessionsDeleteOld(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	// Quatro sessões da mesma conta; três ficam velhas de jeitos diferentes.
	ids := make([]uuid.UUID, 4)
	for i := range ids {
		v := sentVerification(t, repo, verification.ChannelSMS, "+5512991234567")
		s := newAppSession()
		if _, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), s); err != nil {
			t.Fatalf("ConfirmAppLogin: %v", err)
		}
		ids[i] = s.ID
	}
	for _, update := range []string{
		`UPDATE sessions SET revoked_at = now() - interval '31 days', revoked_reason = 'logout' WHERE id = $1::uuid`,
		`UPDATE sessions SET expires_at = now() - interval '31 days' WHERE id = $1::uuid`,
		`UPDATE sessions SET refresh_expires_at = now() - interval '31 days' WHERE id = $1::uuid`,
	} {
		id := ids[0]
		ids = ids[1:]
		if _, err := pool.Exec(ctx, update, id.String()); err != nil {
			t.Fatal(err)
		}
	}

	deleted, err := NewSessions(pool).DeleteOld(ctx)
	if err != nil {
		t.Fatalf("DeleteOld: %v", err)
	}
	if deleted != 3 {
		t.Errorf("apagou %d, esperado 3", deleted)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE id = $1::uuid`, ids[0].String()); n != 1 {
		t.Error("apagou a sessão que ainda vale")
	}
}
