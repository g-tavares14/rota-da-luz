package postgres

import (
	"context"
	"errors"
	"fmt"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/g-tavares14/rota-da-luz/api/internal/profile"
)

// Profiles cuida da tabela profiles.
type Profiles struct {
	pool *pgxpool.Pool
}

// NewProfiles cria o repositório.
func NewProfiles(pool *pgxpool.Pool) *Profiles {
	return &Profiles{pool: pool}
}

// Save troca o perfil inteiro da conta e liga profile_complete, numa
// transação só, e devolve a hora da gravação. O perfil anterior some: não
// há histórico (seção 5 da especificação do cadastro). O UpdatedAt de p não
// é usado.
func (r *Profiles) Save(ctx context.Context, accountID uuid.UUID, p profile.Stored) (time.Time, error) {
	var updatedAt time.Time
	err := pgx.BeginFunc(ctx, r.pool, func(tx pgx.Tx) error {
		err := tx.QueryRow(ctx, `
			INSERT INTO profiles (
				account_id, full_name, cpf_encrypted, cpf_masked,
				emergency_name, emergency_phone, travel_mode)
			VALUES ($1::uuid, $2, $3, $4, $5, $6, $7)
			ON CONFLICT (account_id) DO UPDATE SET
				full_name = EXCLUDED.full_name,
				cpf_encrypted = EXCLUDED.cpf_encrypted,
				cpf_masked = EXCLUDED.cpf_masked,
				emergency_name = EXCLUDED.emergency_name,
				emergency_phone = EXCLUDED.emergency_phone,
				travel_mode = EXCLUDED.travel_mode,
				updated_at = EXCLUDED.updated_at
			RETURNING updated_at`,
			accountID.String(), p.FullName, p.CPFEncrypted, p.CPFMasked,
			p.EmergencyContact.Name, p.EmergencyContact.Phone, p.TravelMode,
		).Scan(&updatedAt)
		if err != nil {
			return fmt.Errorf("gravar perfil: %w", err)
		}
		if _, err := tx.Exec(ctx, `UPDATE accounts SET profile_complete = true WHERE id = $1::uuid`, accountID.String()); err != nil {
			return fmt.Errorf("completar conta: %w", err)
		}
		return nil
	})
	if err != nil {
		return time.Time{}, fmt.Errorf("postgres: salvar perfil: %w", err)
	}
	return updatedAt, nil
}

// ByAccount lê o perfil da conta sem buscar cpf_encrypted (decisão 0021).
// Sem perfil: profile.ErrNotFound.
func (r *Profiles) ByAccount(ctx context.Context, accountID uuid.UUID) (profile.Profile, error) {
	var p profile.Profile
	err := r.pool.QueryRow(ctx, `
		SELECT full_name, cpf_masked,
		       emergency_name, emergency_phone, travel_mode, updated_at
		FROM profiles WHERE account_id = $1::uuid`,
		accountID.String(),
	).Scan(&p.FullName, &p.CPFMasked,
		&p.EmergencyContact.Name, &p.EmergencyContact.Phone, &p.TravelMode, &p.UpdatedAt)
	if errors.Is(err, pgx.ErrNoRows) {
		return profile.Profile{}, profile.ErrNotFound
	}
	if err != nil {
		return profile.Profile{}, fmt.Errorf("postgres: ler perfil: %w", err)
	}
	return p, nil
}
