package postgres

import (
	"bytes"
	"context"
	"errors"
	"reflect"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
)

// openAccount abre uma sessão do app e devolve a conta dona.
func openAccount(t *testing.T, pool *pgxpool.Pool, phone string) uuid.UUID {
	t.Helper()
	s, _ := openAppSession(t, pool, phone)
	current, err := NewSessions(pool).AppSessionByAccessHash(context.Background(), s.AccessHash)
	if err != nil {
		t.Fatalf("AppSessionByAccessHash: %v", err)
	}
	return current.Account.ID
}

// storedProfile é um perfil pronto para gravar, com o CPF cifrado de verdade.
func storedProfile(t *testing.T, accountID uuid.UUID) profile.Stored {
	t.Helper()
	c, err := profile.NewCPFCipher([profile.KeySize]byte{1})
	if err != nil {
		t.Fatalf("NewCPFCipher: %v", err)
	}
	return profile.Stored{
		Profile: profile.Profile{
			FullName:         "Ana Paula Ribeiro",
			CPFMasked:        profile.MaskCPF("52998224725"),
			EmergencyContact: profile.Contact{Name: "Marcos (irmão)", Phone: "+5512998765432"},
			TravelMode:       profile.TravelWalk,
		},
		CPFEncrypted: c.Encrypt(accountID, "52998224725"),
	}
}

func TestProfilesSave(t *testing.T) {
	pool := testPool(t)
	profiles := NewProfiles(pool)
	ctx := context.Background()
	account := openAccount(t, pool, "+5512991234567")
	other := openAccount(t, pool, "+5512991234568")

	if _, err := profiles.ByAccount(ctx, account); !errors.Is(err, profile.ErrNotFound) {
		t.Errorf("antes do cadastro: erro = %v, esperado profile.ErrNotFound", err)
	}

	first := storedProfile(t, account)
	var err error
	if first.UpdatedAt, err = profiles.Save(ctx, account, first); err != nil {
		t.Fatalf("Save: %v", err)
	}
	got, err := profiles.ByAccount(ctx, account)
	if err != nil {
		t.Fatalf("ByAccount: %v", err)
	}
	if !got.UpdatedAt.Equal(first.UpdatedAt) || got.UpdatedAt.IsZero() {
		t.Errorf("updated_at = %v, esperado %v", got.UpdatedAt, first.UpdatedAt)
	}
	wantFirst := profile.Profile{
		FullName:         first.FullName,
		CPFMasked:        first.CPFMasked,
		EmergencyContact: first.EmergencyContact,
		TravelMode:       first.TravelMode,
		UpdatedAt:        first.UpdatedAt,
	}
	got.UpdatedAt = first.UpdatedAt
	if !reflect.DeepEqual(got, wantFirst) {
		t.Errorf("perfil = %+v, esperado %+v", got, wantFirst)
	}
	const complete = `SELECT count(*) FROM accounts WHERE id = $1::uuid AND profile_complete`
	if countRows(t, pool, complete, account.String()) != 1 {
		t.Error("o primeiro cadastro não completou a conta")
	}
	if countRows(t, pool, complete, other.String()) != 0 {
		t.Error("o cadastro completou a conta de outra pessoa")
	}

	// A edição troca tudo, mantém a conta completa e a data do cadastro.
	if _, err := pool.Exec(ctx, `
		UPDATE profiles SET created_at = created_at - interval '1 hour', updated_at = updated_at - interval '1 hour'
		WHERE account_id = $1::uuid`, account.String()); err != nil {
		t.Fatal(err)
	}
	second := storedProfile(t, account)
	second.FullName = "Ana Paula de Souza"
	second.CPFMasked = profile.MaskCPF("11122230109")
	second.EmergencyContact = profile.Contact{Name: "Rita (mãe)", Phone: "+5511987654321"}
	second.TravelMode = profile.TravelBike
	if second.UpdatedAt, err = profiles.Save(ctx, account, second); err != nil {
		t.Fatalf("Save de novo: %v", err)
	}
	if got, err = profiles.ByAccount(ctx, account); err != nil {
		t.Fatalf("ByAccount: %v", err)
	}
	wantSecond := profile.Profile{
		FullName:         second.FullName,
		CPFMasked:        second.CPFMasked,
		EmergencyContact: second.EmergencyContact,
		TravelMode:       second.TravelMode,
		UpdatedAt:        second.UpdatedAt,
	}
	got.UpdatedAt = second.UpdatedAt
	if !reflect.DeepEqual(got, wantSecond) {
		t.Errorf("perfil depois da edição = %+v, esperado %+v", got, wantSecond)
	}
	if second.UpdatedAt.Sub(first.UpdatedAt) < 0 || second.UpdatedAt.Sub(first.UpdatedAt) > time.Minute {
		t.Errorf("updated_at da edição = %v, esperado logo depois de %v", second.UpdatedAt, first.UpdatedAt)
	}
	if countRows(t, pool, complete, account.String()) != 1 {
		t.Error("a edição deixou a conta incompleta")
	}
	if countRows(t, pool, `
		SELECT count(*) FROM profiles
		WHERE account_id = $1::uuid AND created_at < now() - interval '59 minutes'`, account.String()) != 1 {
		t.Error("a edição trocou a data do cadastro ou criou outra linha")
	}
}

func TestProfilesNeverStorePlainCPF(t *testing.T) {
	pool := testPool(t)
	profiles := NewProfiles(pool)
	ctx := context.Background()
	account := openAccount(t, pool, "+5512991234567")

	if _, err := profiles.Save(ctx, account, storedProfile(t, account)); err != nil {
		t.Fatalf("Save: %v", err)
	}
	var encrypted []byte
	if err := pool.QueryRow(ctx, `SELECT cpf_encrypted FROM profiles WHERE account_id = $1::uuid`, account.String()).Scan(&encrypted); err != nil {
		t.Fatalf("ler cpf_encrypted: %v", err)
	}
	if bytes.Contains(encrypted, []byte("52998224725")) {
		t.Error("a coluna tem o CPF em texto")
	}
	if n := countRows(t, pool, `SELECT count(*) FROM profiles p WHERE p::text LIKE '%52998224725%'`); n != 0 {
		t.Error("alguma coluna do perfil tem o CPF em texto")
	}
}

func TestProfilesSaveIsAllOrNothing(t *testing.T) {
	pool := testPool(t)
	profiles := NewProfiles(pool)
	ctx := context.Background()

	// O banco recusa o que a camada do cadastro não devia deixar passar, e
	// a conta continua incompleta.
	for _, tc := range []struct {
		name   string
		change func(*profile.Stored)
	}{
		{"nome curto", func(p *profile.Stored) { p.FullName = "An" }},
		{"CPF em texto", func(p *profile.Stored) { p.CPFEncrypted = []byte("52998224725") }},
		{"CPF inteiro na máscara", func(p *profile.Stored) { p.CPFMasked = "529.982.247-25" }},
		{"nome do contato curto", func(p *profile.Stored) { p.EmergencyContact.Name = "M" }},
		{"celular fora do E.164", func(p *profile.Stored) { p.EmergencyContact.Phone = "(12) 99876-5432" }},
		{"modo desconhecido", func(p *profile.Stored) { p.TravelMode = "car" }},
	} {
		t.Run(tc.name, func(t *testing.T) {
			account := openAccount(t, pool, "+5512991234567")
			p := storedProfile(t, account)
			tc.change(&p)
			if _, err := profiles.Save(ctx, account, p); err == nil {
				t.Error("o banco aceitou o perfil")
			}
			if countRows(t, pool, `SELECT count(*) FROM profiles`) != 0 ||
				countRows(t, pool, `SELECT count(*) FROM accounts WHERE profile_complete`) != 0 {
				t.Error("o erro deixou o cadastro pela metade")
			}
		})
	}

	// Uma conta que foi apagada no meio do pedido.
	missing := uuid.NewV4()
	if _, err := profiles.Save(ctx, missing, storedProfile(t, missing)); err == nil {
		t.Error("gravou o perfil de uma conta que não existe")
	}
}

func TestDeleteAccountDeletesProfile(t *testing.T) {
	pool := testPool(t)
	profiles := NewProfiles(pool)
	ctx := context.Background()
	account := openAccount(t, pool, "+5512991234567")
	if _, err := profiles.Save(ctx, account, storedProfile(t, account)); err != nil {
		t.Fatalf("Save: %v", err)
	}

	if _, err := pool.Exec(ctx, `DELETE FROM accounts WHERE id = $1::uuid`, account.String()); err != nil {
		t.Fatalf("apagar conta: %v", err)
	}
	if _, err := profiles.ByAccount(ctx, account); !errors.Is(err, profile.ErrNotFound) {
		t.Errorf("erro = %v, esperado profile.ErrNotFound", err)
	}
	if n := countRows(t, pool, `SELECT count(*) FROM sessions WHERE account_id = $1::uuid`, account.String()); n != 0 {
		t.Errorf("sobraram %d sessões da conta apagada", n)
	}
}
