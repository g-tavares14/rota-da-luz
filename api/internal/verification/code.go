package verification

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"fmt"
	"math/big"
	"uuid"
)

// codeSpace é a quantidade de códigos possíveis: 000000 a 999999.
var codeSpace = big.NewInt(1_000_000)

// GenerateCode sorteia um código de 6 números com crypto/rand.
// Zeros à esquerda contam: "004512" é um código válido.
func GenerateCode() (string, error) {
	n, err := rand.Int(rand.Reader, codeSpace)
	if err != nil {
		return "", fmt.Errorf("verificação: sorteio do código: %w", err)
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

// Hasher calcula e confere o hash dos códigos com HMAC-SHA256 (seção 3.5).
// Sem a chave, quem copiar o banco não consegue descobrir os códigos.
type Hasher struct {
	key []byte
}

// NewHasher cria um Hasher com a chave secreta do servidor (CODE_SECRET).
func NewHasher(key []byte) Hasher {
	return Hasher{key: key}
}

// Hash devolve HMAC-SHA256(chave, id:código). O id entra para dois códigos
// iguais em verificações diferentes não terem o mesmo hash.
func (h Hasher) Hash(id uuid.UUID, code string) []byte {
	mac := hmac.New(sha256.New, h.key)
	mac.Write([]byte(id.String() + ":" + code))
	return mac.Sum(nil)
}

// Check confere o código em tempo constante.
func (h Hasher) Check(hash []byte, id uuid.UUID, code string) bool {
	return hmac.Equal(hash, h.Hash(id, code))
}
