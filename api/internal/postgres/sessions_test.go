package postgres

import (
	"context"
	"errors"
	"testing"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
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

func TestAppSessionByAccessHash(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	sessions := NewSessions(pool)
	ctx := context.Background()

	// confirm abre uma sessão para o destino e devolve a sessão gravada.
	confirm := func(channel verification.Channel, destination string) session.NewApp {
		t.Helper()
		v := sentVerification(t, repo, channel, destination)
		s := newAppSession()
		if _, _, err := repo.ConfirmAppLogin(ctx, v.ID, decideWith(true), s); err != nil {
			t.Fatalf("ConfirmAppLogin: %v", err)
		}
		return s
	}

	byPhone := confirm(verification.ChannelSMS, "+5512991234567")
	got, err := sessions.AppSessionByAccessHash(ctx, byPhone.AccessHash)
	if err != nil {
		t.Fatalf("AppSessionByAccessHash: %v", err)
	}
	if got.ID != byPhone.ID || got.Account.ID == (uuid.UUID{}) {
		t.Errorf("sessão = %+v, esperado id %v e a conta", got, byPhone.ID)
	}
	if got.Account.Phone != "+5512991234567" || got.Account.Email != "" || got.Account.ProfileComplete {
		t.Errorf("conta = %+v, esperado só o celular e cadastro incompleto", got.Account)
	}

	byEmail := confirm(verification.ChannelEmail, "ana@example.com")
	got, err = sessions.AppSessionByAccessHash(ctx, byEmail.AccessHash)
	if err != nil {
		t.Fatalf("AppSessionByAccessHash: %v", err)
	}
	if got.Account.Email != "ana@example.com" || got.Account.Phone != "" {
		t.Errorf("conta = %+v, esperado só o e-mail", got.Account)
	}

	// Nenhum destes abre a sessão.
	revoked := confirm(verification.ChannelSMS, "+5512991234568")
	accessExpired := confirm(verification.ChannelSMS, "+5512991234569")
	maxAgeExpired := confirm(verification.ChannelSMS, "+5512991234560")
	for _, update := range []struct {
		query string
		id    uuid.UUID
	}{
		{`UPDATE sessions SET revoked_at = now(), revoked_reason = 'logout' WHERE id = $1::uuid`, revoked.ID},
		{`UPDATE sessions SET token_expires_at = now() - interval '1 second' WHERE id = $1::uuid`, accessExpired.ID},
		{`UPDATE sessions SET expires_at = now() - interval '1 second' WHERE id = $1::uuid`, maxAgeExpired.ID},
	} {
		if _, err := pool.Exec(ctx, update.query, update.id.String()); err != nil {
			t.Fatal(err)
		}
	}
	for _, tc := range []struct {
		name string
		hash []byte
	}{
		{"revogada", revoked.AccessHash},
		{"acesso vencido", accessExpired.AccessHash},
		{"prazo máximo vencido", maxAgeExpired.AccessHash},
		{"token de renovação", byPhone.RefreshHash},
		{"desconhecido", session.Hash("rdl_at_desconhecido")},
	} {
		if _, err := sessions.AppSessionByAccessHash(ctx, tc.hash); !errors.Is(err, session.ErrNotFound) {
			t.Errorf("%s: erro = %v, esperado session.ErrNotFound", tc.name, err)
		}
	}
}
