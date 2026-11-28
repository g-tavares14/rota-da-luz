package session

import (
	"context"
	"errors"
	"strings"
	"testing"
	"uuid"
)

func TestServiceLogout(t *testing.T) {
	current := Current{ID: uuid.NewV4(), Account: AccountDetails{ID: uuid.NewV4()}}
	repo := &fakeRepo{}
	service, logs := newTestService(repo)

	// O app pode desistir do pedido no meio; a revogação vai até o fim.
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := service.Logout(ctx, current); err != nil {
		t.Fatalf("Logout: %v", err)
	}
	if repo.calls != 1 || repo.gotRevoke != current.ID || repo.gotReason != RevokedLogout {
		t.Errorf("revogou %v com %q (%d vezes), esperado %v com logout", repo.gotRevoke, repo.gotReason, repo.calls, current.ID)
	}
	if repo.revokeCtxErr != nil {
		t.Errorf("o repositório recebeu um contexto já cancelado: %v", repo.revokeCtxErr)
	}
	for _, want := range []string{"sessão do app encerrada", current.ID.String(), current.Account.ID.String()} {
		if !strings.Contains(logs.String(), want) {
			t.Errorf("log = %s, esperado %q", logs.String(), want)
		}
	}
}

func TestServiceLogoutDatabaseError(t *testing.T) {
	fail := errors.New("banco fora")
	service, logs := newTestService(&fakeRepo{err: fail})
	if err := service.Logout(context.Background(), Current{ID: uuid.NewV4()}); !errors.Is(err, fail) {
		t.Errorf("erro = %v, esperado a falha do banco", err)
	}
	if strings.Contains(logs.String(), "encerrada") {
		t.Error("o log diz que a sessão foi encerrada sem ter sido")
	}
}
