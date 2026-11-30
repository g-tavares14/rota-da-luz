package session

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/netip"
	"strings"
	"testing"
	"time"
	"uuid"
)

func TestValidRefreshToken(t *testing.T) {
	_, tokens := NewAppSession(netip.MustParseAddr("203.0.113.7"), "teste", DefaultAppPolicy)
	for _, tc := range []struct {
		name  string
		token string
		want  bool
	}{
		{"renovação", tokens.Refresh, true},
		{"acesso", tokens.Access, false},
		{"curto", tokens.Refresh[:len(tokens.Refresh)-1], false},
		{"sem prefixo", strings.TrimPrefix(tokens.Refresh, PrefixRefresh), false},
		{"vazio", "", false},
	} {
		if got := ValidRefreshToken(tc.token); got != tc.want {
			t.Errorf("%s: ValidRefreshToken = %v, esperado %v", tc.name, got, tc.want)
		}
	}
}

func TestDecideRefresh(t *testing.T) {
	now := time.Date(2027, 3, 10, 10, 0, 0, 0, time.UTC)
	active := Stored{
		ID:               uuid.NewV4(),
		ExpiresAt:        now.Add(300 * 24 * time.Hour),
		RefreshExpiresAt: now.Add(80 * 24 * time.Hour),
	}
	// rotated é o token anterior, ago depois da troca, com o par atual já
	// usado pelo app.
	rotated := func(ago time.Duration) Stored {
		s := active
		s.Previous = true
		s.RotatedAt = now.Add(-ago)
		s.AccessUsed = true
		return s
	}
	// lost é o mesmo, mas o par atual nunca foi usado: a resposta da troca
	// se perdeu.
	lost := func(ago time.Duration) Stored {
		s := rotated(ago)
		s.AccessUsed = false
		return s
	}
	with := func(change func(*Stored)) Stored {
		s := active
		change(&s)
		return s
	}

	cases := []struct {
		name       string
		stored     Stored
		wantAction RefreshAction
		wantErr    error
	}{
		// Os casos da seção 3.2.
		{"token atual troca", active, RefreshRotate, nil},
		{"anterior dentro dos 2 min", rotated(90 * time.Second), RefreshRetry, nil},
		{"anterior no limite dos 2 min", rotated(2 * time.Minute), RefreshRetry, nil},
		{"anterior depois dos 2 min", rotated(2*time.Minute + time.Second), RefreshRevoke, ErrSessionRevoked},
		// Falta de internet nunca derruba a sessão (seção 3.4).
		{"anterior dentro dos 2 min, par nunca usado", lost(30 * time.Second), RefreshRetry, nil},
		{"anterior 3 horas depois, par nunca usado", lost(3 * time.Hour), RefreshRetry, nil},
		{"anterior 30 dias depois, par nunca usado", lost(30 * 24 * time.Hour), RefreshRetry, nil},
		// Sessões que já não renovam.
		{"revogada", with(func(s *Stored) { s.Revoked = true }), 0, ErrSessionRevoked},
		{"revogada, pelo anterior", with(func(s *Stored) { s.Revoked = true; s.Previous = true; s.RotatedAt = now }), 0, ErrSessionRevoked},
		{"90 dias sem uso", with(func(s *Stored) { s.RefreshExpiresAt = now }), 0, ErrSessionExpired},
		{"prazo máximo", with(func(s *Stored) { s.ExpiresAt = now.Add(-time.Second) }), 0, ErrSessionExpired},
		// Decisão 0020: o par tirado do lugar por um pedido repetido.
		{"par tirado do lugar", with(func(s *Stored) { s.Orphaned = true; s.Previous = true }), RefreshRevoke, ErrSessionRevoked},
		{"par tirado do lugar, sessão já revogada", with(func(s *Stored) { s.Orphaned = true; s.Revoked = true }), 0, ErrSessionRevoked},
		{"vencida, pelo anterior", with(func(s *Stored) { s.ExpiresAt = now; s.Previous = true; s.RotatedAt = now.Add(-time.Hour) }), 0, ErrSessionExpired},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			action, err := DefaultAppPolicy.DecideRefresh(tc.stored, now)
			if action != tc.wantAction || !errors.Is(err, tc.wantErr) || (tc.wantErr == nil && err != nil) {
				t.Errorf("DecideRefresh = (%v, %v), esperado (%v, %v)", action, err, tc.wantAction, tc.wantErr)
			}
		})
	}
}

// fakeRepo cumpre Repository: chama decide com stored e devolve o que foi
// configurado.
type fakeRepo struct {
	stored  Stored
	notSeen bool
	account Account
	expiry  Expiry
	err     error

	calls   int
	gotHash []byte
	gotNext Rotation
	action  RefreshAction

	gotRevoke    uuid.UUID
	gotReason    RevokedReason
	revokeCtxErr error
}

func (f *fakeRepo) AppSessionByAccessHash(context.Context, []byte) (Current, error) {
	return Current{}, nil
}

func (f *fakeRepo) RevokeApp(ctx context.Context, id uuid.UUID, reason RevokedReason) error {
	f.calls++
	f.gotRevoke = id
	f.gotReason = reason
	f.revokeCtxErr = ctx.Err()
	return f.err
}

func (f *fakeRepo) RefreshApp(_ context.Context, hash []byte, decide func(Stored, time.Time) (RefreshAction, error), next Rotation) (Account, Expiry, error) {
	f.calls++
	f.gotHash = hash
	f.gotNext = next
	if f.notSeen {
		return Account{}, Expiry{}, ErrInvalidRefreshToken
	}
	action, err := decide(f.stored, time.Date(2027, 3, 10, 10, 0, 0, 0, time.UTC))
	f.action = action
	if err != nil {
		return Account{}, Expiry{}, err
	}
	if f.err != nil {
		return Account{}, Expiry{}, f.err
	}
	return f.account, f.expiry, nil
}

func newTestService(repo Repository) (*Service, *bytes.Buffer) {
	var logs bytes.Buffer
	return NewService(repo, slog.New(slog.NewJSONHandler(&logs, nil))), &logs
}

func TestServiceRefresh(t *testing.T) {
	now := time.Date(2027, 3, 10, 10, 0, 0, 0, time.UTC)
	_, old := NewAppSession(netip.MustParseAddr("203.0.113.7"), "teste", DefaultAppPolicy)
	repo := &fakeRepo{
		stored:  Stored{ID: uuid.NewV4(), ExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(time.Hour)},
		account: Account{ID: uuid.NewV4(), ProfileComplete: true},
		expiry:  Expiry{AccessExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(90 * 24 * time.Hour)},
	}
	service, logs := newTestService(repo)

	issued, err := service.Refresh(context.Background(), old.Refresh)
	if err != nil {
		t.Fatalf("Refresh: %v", err)
	}
	if !bytes.Equal(repo.gotHash, Hash(old.Refresh)) {
		t.Error("o repositório não recebeu o hash do token")
	}
	if !ValidAccessToken(issued.Access) || !ValidRefreshToken(issued.Refresh) || issued.Refresh == old.Refresh {
		t.Errorf("par novo = %+v, esperado tokens novos com o formato certo", issued.Tokens)
	}
	if !bytes.Equal(repo.gotNext.AccessHash, Hash(issued.Access)) || !bytes.Equal(repo.gotNext.RefreshHash, Hash(issued.Refresh)) {
		t.Error("os hashes gravados não são os dos tokens entregues")
	}
	if repo.gotNext.Policy != DefaultAppPolicy {
		t.Errorf("prazos = %+v, esperado os da especificação", repo.gotNext.Policy)
	}
	if issued.Account != repo.account || issued.Expiry != repo.expiry {
		t.Errorf("sessão = %+v", issued)
	}
	if strings.Contains(logs.String(), old.Refresh) || strings.Contains(logs.String(), issued.Refresh) || strings.Contains(logs.String(), issued.Access) {
		t.Error("um token foi parar no log")
	}
}

func TestServiceRefreshErrors(t *testing.T) {
	_, tokens := NewAppSession(netip.MustParseAddr("203.0.113.7"), "teste", DefaultAppPolicy)

	t.Run("sem o formato não vai ao banco", func(t *testing.T) {
		repo := &fakeRepo{}
		service, _ := newTestService(repo)
		for _, token := range []string{"", tokens.Access, "rdl_rt_curto"} {
			if _, err := service.Refresh(context.Background(), token); !errors.Is(err, ErrInvalidRefreshToken) {
				t.Errorf("%q: erro = %v, esperado ErrInvalidRefreshToken", token, err)
			}
		}
		if repo.calls != 0 {
			t.Errorf("foi ao banco %d vezes", repo.calls)
		}
	})

	t.Run("desconhecido", func(t *testing.T) {
		service, _ := newTestService(&fakeRepo{notSeen: true})
		if _, err := service.Refresh(context.Background(), tokens.Refresh); !errors.Is(err, ErrInvalidRefreshToken) {
			t.Errorf("erro = %v, esperado ErrInvalidRefreshToken", err)
		}
	})

	t.Run("reuso fica no log", func(t *testing.T) {
		now := time.Date(2027, 3, 10, 10, 0, 0, 0, time.UTC)
		id := uuid.NewV4()
		repo := &fakeRepo{stored: Stored{
			ID: id, ExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(time.Hour),
			Previous: true, RotatedAt: now.Add(-time.Hour), AccessUsed: true,
		}}
		service, logs := newTestService(repo)
		if _, err := service.Refresh(context.Background(), tokens.Refresh); !errors.Is(err, ErrSessionRevoked) {
			t.Fatalf("erro = %v, esperado ErrSessionRevoked", err)
		}
		if repo.action != RefreshRevoke {
			t.Errorf("ação = %v, esperado RefreshRevoke", repo.action)
		}
		if !strings.Contains(logs.String(), id.String()) || !strings.Contains(logs.String(), `"level":"WARN"`) {
			t.Errorf("log = %s, esperado um aviso com o id da sessão", logs.String())
		}
	})

	t.Run("par tirado do lugar fica no log", func(t *testing.T) {
		now := time.Date(2027, 3, 10, 10, 0, 0, 0, time.UTC)
		id := uuid.NewV4()
		repo := &fakeRepo{stored: Stored{
			ID: id, ExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(time.Hour),
			Previous: true, Orphaned: true,
		}}
		service, logs := newTestService(repo)
		if _, err := service.Refresh(context.Background(), tokens.Refresh); !errors.Is(err, ErrSessionRevoked) {
			t.Fatalf("erro = %v, esperado ErrSessionRevoked", err)
		}
		if !strings.Contains(logs.String(), "tirado do lugar") || !strings.Contains(logs.String(), id.String()) {
			t.Errorf("log = %s, esperado o aviso do par tirado do lugar com o id da sessão", logs.String())
		}
	})

	t.Run("falha do banco", func(t *testing.T) {
		now := time.Date(2027, 3, 10, 10, 0, 0, 0, time.UTC)
		fail := errors.New("banco fora")
		service, _ := newTestService(&fakeRepo{
			stored: Stored{ExpiresAt: now.Add(time.Hour), RefreshExpiresAt: now.Add(time.Hour)},
			err:    fail,
		})
		if _, err := service.Refresh(context.Background(), tokens.Refresh); !errors.Is(err, fail) {
			t.Errorf("erro = %v, esperado a falha do banco", err)
		}
	})
}
