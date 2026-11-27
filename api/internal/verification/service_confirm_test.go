package verification

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// sentFor grava no repositório falso uma verificação do app já enviada com
// o código "004512".
func sentFor(f serviceFixture) Verification {
	id := uuid.NewV4()
	v := Verification{
		ID:          id,
		Channel:     ChannelSMS,
		Destination: "+5512991234567",
		Purpose:     PurposeAppLogin,
		CodeHash:    f.hasher.Hash(id, "004512"),
		Status:      StatusSent,
		CreatedAt:   f.now.Add(-time.Minute),
		ExpiresAt:   f.now.Add(9 * time.Minute),
	}
	if f.repo.byID == nil {
		f.repo.byID = map[uuid.UUID]Verification{}
	}
	f.repo.byID[id] = v
	return v
}

func TestConfirmAppLoginRightCode(t *testing.T) {
	f := newFixture()
	f.repo.account = session.Account{ID: uuid.NewV4()}
	v := sentFor(f)

	issued, err := f.svc.ConfirmAppLogin(context.Background(), ConfirmRequest{
		ID: v.ID, Code: "004512", IP: testIP, UserAgent: "RotaDaLuz/1.0",
	})
	if err != nil {
		t.Fatalf("erro inesperado: %v", err)
	}

	if !strings.HasPrefix(issued.Access, session.PrefixAccess) || !strings.HasPrefix(issued.Refresh, session.PrefixRefresh) {
		t.Errorf("tokens = %q e %q, sem os prefixos", issued.Access, issued.Refresh)
	}
	if issued.Account != f.repo.account {
		t.Errorf("conta = %+v, esperado %+v", issued.Account, f.repo.account)
	}
	if !issued.AccessExpiresAt.Equal(f.now.Add(time.Hour)) {
		t.Errorf("acesso vence em %v, esperado %v", issued.AccessExpiresAt, f.now.Add(time.Hour))
	}
	if got := f.repo.byID[v.ID]; got.Status != StatusConfirmed || got.Attempts != 1 {
		t.Errorf("verificação = %s com %d tentativas, esperado confirmed com 1", got.Status, got.Attempts)
	}

	if len(f.repo.sessions) != 1 {
		t.Fatalf("gravou %d sessões, esperado 1", len(f.repo.sessions))
	}
	s := f.repo.sessions[0]
	if !bytes.Equal(s.AccessHash, session.Hash(issued.Access)) || !bytes.Equal(s.RefreshHash, session.Hash(issued.Refresh)) {
		t.Error("a sessão gravada não tem os hashes dos tokens devolvidos")
	}
	if s.IP != testIP || s.UserAgent != "RotaDaLuz/1.0" || s.Policy != session.DefaultAppPolicy {
		t.Errorf("sessão gravada = %+v", s)
	}
}

func TestConfirmAppLoginWrongCode(t *testing.T) {
	f := newFixture()
	v := sentFor(f)

	_, err := f.svc.ConfirmAppLogin(context.Background(), ConfirmRequest{ID: v.ID, Code: "004513", IP: testIP})

	var wrong *WrongCodeError
	if !errors.As(err, &wrong) || wrong.Remaining != 4 {
		t.Fatalf("erro = %v, esperado código errado com 4 restantes", err)
	}
	if got := f.repo.byID[v.ID]; got.Attempts != 1 || got.Status != StatusSent {
		t.Errorf("verificação = %s com %d tentativas, esperado sent com 1", got.Status, got.Attempts)
	}
	if len(f.repo.sessions) != 0 {
		t.Error("abriu sessão com o código errado")
	}
}

// O código de uma verificação não serve para outra: o id entra no HMAC.
func TestConfirmAppLoginCodeFromAnotherVerification(t *testing.T) {
	f := newFixture()
	v := sentFor(f)
	other := sentFor(f)
	v.CodeHash = other.CodeHash
	f.repo.byID[v.ID] = v

	_, err := f.svc.ConfirmAppLogin(context.Background(), ConfirmRequest{ID: v.ID, Code: "004512", IP: testIP})

	var wrong *WrongCodeError
	if !errors.As(err, &wrong) {
		t.Errorf("erro = %v, esperado código errado", err)
	}
}

func TestConfirmAppLoginInvalidFormat(t *testing.T) {
	f := newFixture()
	v := sentFor(f)

	for _, code := range []string{"", "12345", "abcdef", "1234567"} {
		_, err := f.svc.ConfirmAppLogin(context.Background(), ConfirmRequest{ID: v.ID, Code: code, IP: testIP})
		if !errors.Is(err, ErrInvalidCode) {
			t.Errorf("código %q: erro = %v, esperado ErrInvalidCode", code, err)
		}
	}
	if got := f.repo.byID[v.ID]; got.Attempts != 0 {
		t.Errorf("gastou %d tentativas com código mal formado", got.Attempts)
	}
}

func TestConfirmAppLoginNotFound(t *testing.T) {
	f := newFixture()
	f.repo.byID = map[uuid.UUID]Verification{}

	_, err := f.svc.ConfirmAppLogin(context.Background(), ConfirmRequest{ID: uuid.NewV4(), Code: "004512", IP: testIP})
	if !errors.Is(err, ErrVerificationNotFound) {
		t.Errorf("erro = %v, esperado ErrVerificationNotFound", err)
	}
}
