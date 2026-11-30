package postgres

import (
	"context"
	"testing"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

func TestTryWithLockSkipsWhileHeld(t *testing.T) {
	pool := testPool(t)
	ctx := context.Background()

	entered := make(chan struct{})
	release := make(chan struct{})
	firstDone := make(chan error, 1)

	go func() {
		acquired, err := TryWithLock(ctx, pool, LockCleanup, func(context.Context) error {
			close(entered)
			<-release
			return nil
		})
		if err == nil && !acquired {
			t.Error("a primeira instância não pegou a trava")
		}
		firstDone <- err
	}()
	<-entered

	// Enquanto a primeira segura a trava, a segunda pula sem esperar.
	ran := false
	acquired, err := TryWithLock(ctx, pool, LockCleanup, func(context.Context) error {
		ran = true
		return nil
	})
	if err != nil {
		t.Fatalf("segunda TryWithLock: %v", err)
	}
	if acquired || ran {
		t.Errorf("segunda instância rodou junto (acquired=%v, ran=%v)", acquired, ran)
	}

	close(release)
	if err := <-firstDone; err != nil {
		t.Fatalf("primeira TryWithLock: %v", err)
	}

	// Depois que a primeira solta, a próxima consegue pegar.
	acquired, err = TryWithLock(ctx, pool, LockCleanup, func(context.Context) error {
		ran = true
		return nil
	})
	if err != nil || !acquired || !ran {
		t.Errorf("após soltar: acquired=%v ran=%v err=%v", acquired, ran, err)
	}
}

func TestDeleteInBatches(t *testing.T) {
	pool := testPool(t)
	repo := NewVerifications(pool)
	ctx := context.Background()

	for i := range 5 {
		v := sentVerification(t, repo, verification.ChannelEmail, "lote@example.com")
		if _, err := pool.Exec(ctx, `UPDATE verifications SET created_at = now() - interval '25 hours' WHERE id = $1::uuid`, v.ID.String()); err != nil {
			t.Fatalf("envelhecer %d: %v", i, err)
		}
	}

	deleted, err := deleteInBatches(ctx, pool, 2, `
		DELETE FROM verifications
		WHERE ctid IN (
			SELECT ctid FROM verifications
			WHERE created_at < now() - make_interval(secs => $1)
			LIMIT $2
		)
		AND created_at < now() - make_interval(secs => $1)`,
		verification.Retention.Seconds())
	if err != nil {
		t.Fatalf("deleteInBatches: %v", err)
	}
	if deleted != 5 {
		t.Errorf("apagou %d, esperado 5", deleted)
	}
}
