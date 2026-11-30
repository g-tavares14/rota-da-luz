package profile

import (
	"context"
	"log/slog"
	"time"
	"uuid"

	"github.com/g-tavares14/rota-da-luz/api/internal/session"
)

// Repository guarda os perfis. A implementação fica em internal/postgres.
type Repository interface {
	// Save troca o perfil inteiro da conta e liga profile_complete, numa
	// transação só. Devolve a hora da gravação, pelo relógio do banco.
	Save(ctx context.Context, accountID uuid.UUID, p Stored) (time.Time, error)
	// ByAccount lê o perfil da conta. Sem perfil: ErrNotFound.
	ByAccount(ctx context.Context, accountID uuid.UUID) (Stored, error)
}

// Prazos das operações de perfil no banco.
const (
	readTimeout = 3 * time.Second
	saveTimeout = 5 * time.Second
)

// Service cuida do cadastro. É a única camada que vê o CPF em texto, e só
// na gravação: o repositório recebe o CPF cifrado, e a leitura devolve só o
// mascarado (decisão 0021).
type Service struct {
	repo   Repository
	cipher *CPFCipher
	log    *slog.Logger
}

// NewService cria o serviço do cadastro.
func NewService(repo Repository, cipher *CPFCipher, log *slog.Logger) *Service {
	return &Service{repo: repo, cipher: cipher, log: log}
}

// SaveProfile confere o cadastro e troca o perfil inteiro da conta. Vale
// para o primeiro cadastro e para a edição. Devolve a conta, agora completa,
// e o perfil gravado.
//
// Com campos errados, o erro é um *InvalidError e nada é gravado; qualquer
// outro é falha do banco.
func (s *Service) SaveProfile(ctx context.Context, account session.AccountDetails, in Input) (session.AccountDetails, Profile, error) {
	in, err := in.Normalize(account.Phone)
	if err != nil {
		return session.AccountDetails{}, Profile{}, err
	}

	masked := MaskCPF(in.CPF)
	saveCtx, cancel := context.WithTimeout(ctx, saveTimeout)
	defer cancel()
	updatedAt, err := s.repo.Save(saveCtx, account.ID, Stored{
		FullName:         in.FullName,
		CPFEncrypted:     s.cipher.Encrypt(account.ID, in.CPF),
		CPFMasked:        masked,
		EmergencyContact: in.EmergencyContact,
		TravelMode:       in.TravelMode,
	})
	if err != nil {
		return session.AccountDetails{}, Profile{}, err
	}

	// Só o id: nada do perfil vai para o log (seção 5).
	s.log.InfoContext(ctx, "perfil salvo", slog.String("account_id", account.ID.String()))
	account.ProfileComplete = true
	return account, Profile{
		FullName:         in.FullName,
		CPFMasked:        masked,
		EmergencyContact: in.EmergencyContact,
		TravelMode:       in.TravelMode,
		UpdatedAt:        updatedAt,
	}, nil
}

// ProfileByAccount lê o perfil da conta, com o CPF só mascarado: o cifrado
// nem é aberto. Sem perfil: ErrNotFound. Qualquer outro erro é falha do
// banco.
func (s *Service) ProfileByAccount(ctx context.Context, accountID uuid.UUID) (Profile, error) {
	readCtx, cancel := context.WithTimeout(ctx, readTimeout)
	defer cancel()
	stored, err := s.repo.ByAccount(readCtx, accountID)
	if err != nil {
		return Profile{}, err
	}
	return Profile{
		FullName:         stored.FullName,
		CPFMasked:        stored.CPFMasked,
		EmergencyContact: stored.EmergencyContact,
		TravelMode:       stored.TravelMode,
		UpdatedAt:        stored.UpdatedAt,
	}, nil
}
