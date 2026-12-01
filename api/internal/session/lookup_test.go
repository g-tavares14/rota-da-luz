package session

import (
	"bytes"
	"context"
	"io"
	"log/slog"
	"testing"
	"time"
	"uuid"
)

// lookupRepo é o fakeRepo com a busca pelo token de acesso gravando o que
// recebeu.
type lookupRepo struct {
	*fakeRepo
	current     Current
	gotHash     []byte
	gotDeadline time.Time
}

func (l *lookupRepo) AppSessionByAccessHash(ctx context.Context, hash []byte) (Current, error) {
	l.gotHash = hash
	l.gotDeadline, _ = ctx.Deadline()
	return l.current, nil
}

func TestServiceAppSessionByAccessHashHasDeadline(t *testing.T) {
	repo := &lookupRepo{fakeRepo: &fakeRepo{}, current: Current{ID: uuid.NewV4()}}
	svc := NewService(repo, slog.New(slog.NewTextHandler(io.Discard, nil)))
	hash := []byte("hash-do-acesso")

	before := time.Now()
	got, err := svc.AppSessionByAccessHash(context.Background(), hash)
	if err != nil {
		t.Fatal(err)
	}
	if got.ID != repo.current.ID || !bytes.Equal(repo.gotHash, hash) {
		t.Errorf("a busca não passou o hash ou não devolveu a sessão: %+v", got)
	}
	// Toda rota protegida passa por aqui: sem prazo, um banco lento
	// seguraria os pedidos para sempre.
	if repo.gotDeadline.IsZero() || repo.gotDeadline.After(before.Add(accessLookupTimeout+time.Second)) {
		t.Errorf("prazo da busca = %v, esperado até %s", repo.gotDeadline, accessLookupTimeout)
	}
}
