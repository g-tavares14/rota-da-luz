package postgres

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"strings"
	"unicode/utf8"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/argon2"

	"github.com/g-tavares14/rota-da-luz/api/internal/verification"
)

// Panel administra a equipe da associação, separada das contas do app.
type Panel struct{ Pool *pgxpool.Pool }

const phc = "$argon2id$v=19$m=19456,t=2,p=1$"

func passwordHash(password string, salt []byte) string {
	key := argon2.IDKey([]byte(password), salt, 2, 19456, 1, 32)
	return phc + base64.RawStdEncoding.EncodeToString(salt) + "$" + base64.RawStdEncoding.EncodeToString(key)
}

func matchesPassword(password, hash string) bool {
	encoded, _, _ := strings.Cut(strings.TrimPrefix(hash, phc), "$")
	salt, err := base64.RawStdEncoding.DecodeString(encoded)
	if err != nil || len(salt) != 16 {
		salt = make([]byte, 16)
	}
	candidate := passwordHash(password, salt)
	return subtle.ConstantTimeCompare([]byte(hash), []byte(candidate)) == 1
}

// ManageUser também invalida as sessões na troca da senha.
func (p Panel) ManageUser(ctx context.Context, action, email, name, phone, password string) error {
	dest, err := verification.NormalizeEmail(email)
	if err != nil {
		return err
	}
	var hash string
	if action != "disable" {
		if utf8.RuneCountInString(password) < 12 || len(password) > 1024 {
			return errors.New("use pelo menos 12 caracteres e até 1024 bytes")
		}
		salt := make([]byte, 16)
		rand.Read(salt)
		hash = passwordHash(password, salt)
	}
	if action == "create" {
		mobile, err := verification.NormalizePhone(phone)
		if err != nil {
			return err
		}
		name = strings.TrimSpace(name)
		if name == "" || utf8.RuneCountInString(name) > 100 {
			return errors.New("nome inválido")
		}
		_, err = p.Pool.Exec(ctx, "INSERT INTO panel_users(id,name,email,phone,password_hash) VALUES($1,$2,$3,$4,$5)", uuid.NewV4(), name, dest.Value, mobile.Value, hash)
		return err
	}
	if action != "disable" && action != "password" {
		return errors.New("ação inválida")
	}
	return pgx.BeginFunc(ctx, p.Pool, func(tx pgx.Tx) error {
		var id uuid.UUID
		err := tx.QueryRow(ctx, `UPDATE panel_users SET disabled_at=CASE WHEN $2='' THEN now() END,
 password_hash=coalesce(nullif($2,''),password_hash),password_changed_at=clock_timestamp()
 WHERE email=$1 AND disabled_at IS NULL RETURNING id`, dest.Value, hash).Scan(&id)
		if err != nil {
			return err
		}
		_, err = tx.Exec(ctx, "UPDATE sessions SET revoked_at=now(),revoked_reason='user_disabled' WHERE panel_user_id=$1 AND revoked_at IS NULL", id)
		return err
	})
}
