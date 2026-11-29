package profile

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"testing"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

var testUpdatedAt = time.Date(2027, 3, 10, 9, 5, 0, 0, time.UTC)

// fakeRepo cumpre Repository e guarda os perfis na memória.
type fakeRepo struct {
	profiles map[uuid.UUID]Stored
	err      error
	saves    int
}

func (f *fakeRepo) Save(_ context.Context, accountID uuid.UUID, p Stored) (time.Time, error) {
	f.saves++
	if f.err != nil {
		return time.Time{}, f.err
	}
	p.UpdatedAt = testUpdatedAt
	f.profiles[accountID] = p
	return testUpdatedAt, nil
}

func (f *fakeRepo) ByAccount(_ context.Context, accountID uuid.UUID) (Stored, error) {
	if f.err != nil {
		return Stored{}, f.err
	}
	p, ok := f.profiles[accountID]
	if !ok {
		return Stored{}, ErrNotFound
	}
	return p, nil
}

// newTestService devolve o serviço, o repositório falso e o log.
func newTestService(t *testing.T) (*Service, *fakeRepo, *bytes.Buffer) {
	t.Helper()
	repo := &fakeRepo{profiles: map[uuid.UUID]Stored{}}
	logs := &bytes.Buffer{}
	return NewService(repo, newTestCipher(t, 1), slog.New(slog.NewJSONHandler(logs, nil))), repo, logs
}

// wantNoPersonalData confere que o log não tem nada do cadastro de
// validInput, nem o CPF mascarado. Os trechos são longos para não aparecerem
// por acaso na hora ou no id da conta.
func wantNoPersonalData(t *testing.T, logs *bytes.Buffer) {
	t.Helper()
	for _, secret := range []string{"Ana Paula", "Ribeiro", "Marcos", "52998224725", "982.247", "998765432", "99876-5432", "991234567", "•"} {
		if strings.Contains(logs.String(), secret) {
			t.Errorf("o log tem %q: %s", secret, logs)
		}
	}
}

func TestServiceSaveProfile(t *testing.T) {
	service, repo, logs := newTestService(t)
	account := session.AccountDetails{ID: uuid.NewV4(), Phone: testOwnPhone}

	gotAccount, got, err := service.SaveProfile(context.Background(), account, validInput())
	if err != nil {
		t.Fatalf("SaveProfile: %v", err)
	}
	wantAccount := account
	wantAccount.ProfileComplete = true
	if gotAccount != wantAccount {
		t.Errorf("conta = %+v, esperado %+v", gotAccount, wantAccount)
	}
	want := Profile{
		Input: Input{
			FullName:         "Ana Paula Ribeiro",
			CPF:              "52998224725",
			EmergencyContact: Contact{Name: "Marcos (irmão)", Phone: "+5512998765432"},
			TravelMode:       TravelWalk,
		},
		CPFMasked: "•••.982.247-••",
		UpdatedAt: testUpdatedAt,
	}
	if got != want {
		t.Errorf("perfil = %+v, esperado %+v", got, want)
	}

	// O repositório só recebe o CPF cifrado e mascarado.
	stored := repo.profiles[account.ID]
	if bytes.Contains(stored.CPFEncrypted, []byte("52998224725")) || stored.CPFMasked != "•••.982.247-••" {
		t.Error("o CPF foi para o repositório em texto")
	}

	// O que foi gravado volta igual na leitura.
	read, err := service.ProfileByAccount(context.Background(), account.ID)
	if err != nil {
		t.Fatalf("ProfileByAccount: %v", err)
	}
	if read != want {
		t.Errorf("perfil lido = %+v, esperado %+v", read, want)
	}

	if !strings.Contains(logs.String(), account.ID.String()) {
		t.Errorf("log = %s, esperado o id da conta", logs)
	}
	wantNoPersonalData(t, logs)
}

func TestServiceSaveProfileInvalid(t *testing.T) {
	service, repo, logs := newTestService(t)
	in := validInput()
	in.EmergencyContact.Phone = testOwnPhone

	_, _, err := service.SaveProfile(context.Background(), session.AccountDetails{ID: uuid.NewV4(), Phone: testOwnPhone}, in)
	var invalid *InvalidError
	if !errors.As(err, &invalid) || !errors.Is(invalid.Fields[FieldEmergencyPhone], ErrEmergencyPhoneOwn) {
		t.Errorf("erro = %v, esperado o celular da própria conta", err)
	}
	if repo.saves != 0 {
		t.Error("gravou um cadastro inválido")
	}
	wantNoPersonalData(t, logs)
}

func TestServiceDatabaseError(t *testing.T) {
	service, repo, logs := newTestService(t)
	repo.err = errors.New("banco fora")
	account := session.AccountDetails{ID: uuid.NewV4()}

	gotAccount, _, err := service.SaveProfile(context.Background(), account, validInput())
	if !errors.Is(err, repo.err) || gotAccount.ProfileComplete {
		t.Errorf("SaveProfile = %+v, %v; esperado a falha do banco", gotAccount, err)
	}
	if strings.Contains(logs.String(), "perfil salvo") {
		t.Error("o log diz que o perfil foi salvo sem ter sido")
	}
	if _, err := service.ProfileByAccount(context.Background(), account.ID); !errors.Is(err, repo.err) {
		t.Errorf("ProfileByAccount: erro = %v, esperado a falha do banco", err)
	}
}

func TestServiceProfileByAccountErrors(t *testing.T) {
	service, repo, _ := newTestService(t)
	ctx := context.Background()
	account := session.AccountDetails{ID: uuid.NewV4()}

	if _, err := service.ProfileByAccount(ctx, account.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("sem perfil: erro = %v, esperado ErrNotFound", err)
	}

	// Um CPF copiado para a linha de outra conta não abre, e não pode
	// parecer uma conta sem perfil.
	if _, _, err := service.SaveProfile(ctx, account, validInput()); err != nil {
		t.Fatalf("SaveProfile: %v", err)
	}
	other := uuid.NewV4()
	repo.profiles[other] = repo.profiles[account.ID]
	if got, err := service.ProfileByAccount(ctx, other); err == nil || errors.Is(err, ErrNotFound) || got != (Profile{}) {
		t.Errorf("CPF de outra conta: %+v, %v; esperado erro ao abrir", got, err)
	}
}
